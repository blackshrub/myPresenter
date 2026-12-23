"""Keep PIC file choices until their card and exact file versions reach the booth."""
import asyncio
import json
import logging
from uuid import uuid4

from aiohttp import web
from plan_materials import apply_materials, check, editable, saved_card, select_files, stale


class Placements:
    def __init__(self, plan):
        self.plan, self.db, self.gateway = plan, plan.db, plan.gateway
        self.jobs = {}
        self.committing = set()
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_placements (
                booth TEXT NOT NULL, kind TEXT NOT NULL, document TEXT NOT NULL, item TEXT NOT NULL,
                account TEXT NOT NULL, token TEXT UNIQUE NOT NULL, category TEXT NOT NULL,
                name TEXT NOT NULL, selection TEXT NOT NULL, issue TEXT NOT NULL DEFAULT '',
                proof TEXT NOT NULL DEFAULT '', PRIMARY KEY(booth,kind,document,item),
                FOREIGN KEY(account,booth) REFERENCES pairings(account,booth) ON DELETE CASCADE);
            CREATE TRIGGER IF NOT EXISTS placement_revoke AFTER DELETE ON plan_access
                BEGIN DELETE FROM plan_placements WHERE account=OLD.church||':'||OLD.member; END;
            CREATE TRIGGER IF NOT EXISTS placement_remove AFTER DELETE ON plan_assets
                BEGIN UPDATE plan_placements SET issue='changed' WHERE booth=OLD.booth AND document=OLD.document
                    AND item=OLD.item AND instr(selection,OLD.blob); END;
            CREATE TRIGGER IF NOT EXISTS placement_replace AFTER UPDATE OF blob ON plan_assets
                WHEN OLD.blob<>NEW.blob
                BEGIN UPDATE plan_placements SET issue='changed' WHERE booth=OLD.booth AND document=OLD.document
                    AND item=OLD.item AND instr(selection,OLD.blob); END;
        """)

    def list(self, booth, account):
        return [{k: row[k] for k in row.keys() if k != "selection"} | {"files": json.loads(row["selection"]).get("files", [])}
                for row in self.db.execute("""SELECT kind, document, item, name, token, issue, selection
                    FROM plan_placements WHERE booth=? AND account=?""", (booth, account))]

    def change(self, booth, account, data):
        doc, item, kind = data.get("doc"), data.get("item"), data["kind"]
        check(isinstance(doc, str) and isinstance(item, str))
        key = booth, kind, doc, item
        previous = self.db.execute("""SELECT * FROM plan_placements
            WHERE booth=? AND kind=? AND document=? AND item=?""", key).fetchone()
        if previous and (previous["account"] != account or previous["token"] in self.committing):
            stale()
        if data["action"] == "cancel":
            if not previous or previous["token"] != data.get("token"):
                stale()
            self.finish(previous)
            return web.json_response({"root": item}, headers={"Cache-Control": "no-store"})
        snapshot = self.plan.library.cached(booth)
        if not self.plan.assets.supports(booth, "planMaterials") or snapshot.get("epoch") != data["epoch"]:
            stale()
        pending = self.db.execute("SELECT * FROM plan_pending WHERE booth=? AND kind=? AND document=?", key[:3]).fetchone()
        if pending:
            if (pending["account"] != account or pending["issue"] or
                    self.plan.pending_token(pending) != data.get("pendingToken")):
                stale()
            draft = self.plan.pending_payload(pending, snapshot)["draft"]
            if not draft:
                stale()
            snapshot = {"templates" if kind == "editTemplate" else "rundowns": [draft]}
        elif data.get("pendingToken"):
            stale()
        _, segment, at = saved_card(self.plan, snapshot, kind, data)
        card = segment["items"][at]
        category = card.get("libraryCategory")
        check(category in ("Media", "PPT") and "placeholder" in card and not card.get("sequenceId"))
        if "key" in data:
            asset = next((a for a in self.plan.library.media(booth) if a["key"] == data["key"]), None)
            check(category == "Media" and asset and "files" not in data)
            selection, name = {"key": asset["key"]}, asset["name"]
        else:
            files, args, _ = select_files(card, data.get("files"), (
                f for f in self.plan.assets.shelf(booth) if f["document"] == doc and f["item"] == item))
            selection = {"files": [{"id": f["id"], "version": f["version"]} for f in files]}
            name = args.get("imageTitle", files[0]["name"])
        value = json.dumps(selection)
        if previous and previous["selection"] == value and not previous["issue"]:
            token = previous["token"]
        else:
            if previous and previous["token"] != data.get("token") or not previous and data.get("token"):
                stale()
            token = uuid4().hex
            with self.db:
                self.db.execute("""INSERT OR REPLACE INTO plan_placements
                    (booth,kind,document,item,account,token,category,name,selection) VALUES (?,?,?,?,?,?,?,?,?)""",
                    (*key, account, token, category, name, value))
            self.gateway.plans_changed(booth)
        return web.json_response({"root": item, "queued": True}, headers={"Cache-Control": "no-store"})

    def finish(self, row, issue=""):
        with self.db:
            if issue:
                self.db.execute("UPDATE plan_placements SET issue=? WHERE token=? AND issue=''", (issue, row["token"]))
            else:
                self.db.execute("DELETE FROM plan_placements WHERE token=?", (row["token"],))
        self.gateway.plans_changed(row["booth"])

    def proof(self, booth, card):
        if deck := card.get("presentation", {}).get("presentationId"):
            return deck
        if path := card.get("media", {}).get("path"):
            return self.gateway.digest("plan-media", booth, path)

    def prepared(self, row, card):
        # A lost edit acknowledgement is recoverable without repeating the import.
        with self.db:
            self.db.execute("UPDATE plan_placements SET proof=? WHERE token=?",
                            (self.proof(row["booth"], card), row["token"]))

    def guard(self, row):
        booth = row["booth"]
        self.plan.paired(booth, row["account"])
        if (self.plan.speakers.live(booth) or "planMaterials" not in self.gateway.plan_features.get(booth, ())
                or not self.db.execute("""SELECT 1 FROM plan_placements p WHERE token=? AND issue=''
                    AND NOT EXISTS(SELECT 1 FROM plan_pending d WHERE d.booth=p.booth AND d.kind=p.kind
                        AND d.document=p.document)""", (row["token"],)).fetchone()):
            raise web.HTTPServiceUnavailable()

    def dispatch(self, online):
        for booth in online:
            if (booth in self.jobs or self.plan.speakers.live(booth) or
                    "planMaterials" not in self.gateway.plan_features.get(booth, ())):
                continue
            rows = self.db.execute("""SELECT * FROM plan_placements p WHERE p.booth=? AND issue=''
                AND NOT EXISTS (SELECT 1 FROM plan_pending d WHERE d.booth=p.booth AND d.kind=p.kind
                    AND d.document=p.document)
                AND NOT EXISTS (SELECT 1 FROM json_each(p.selection,'$.files') f
                    LEFT JOIN plan_asset_receipts r ON r.id=json_extract(f.value,'$.id')
                    AND r.version=json_extract(f.value,'$.version') WHERE coalesce(r.confirmed,0)<=0)
                ORDER BY p.rowid LIMIT 8""", (booth,)).fetchall()
            if rows:
                task = asyncio.create_task(self.deliver_batch(rows))
                self.jobs[booth] = task
                task.add_done_callback(lambda _, key=booth: self.jobs.pop(key, None))

    async def deliver_batch(self, rows):
        # Import serially. A fresh check before each card observes any changes
        # made during the previous import, including a switch to Live.
        for row in rows:
            await self.deliver(row)

    async def deliver(self, row):
        booth, kind, doc, token = (row[k] for k in ("booth", "kind", "document", "token"))
        client = ("myPlan", "", "")
        try:
            self.guard(row)
            snapshot, epoch = await self.gateway.plan_exchange(booth, client)
            self.guard(row)
            current = self.plan.document(snapshot, kind, doc)
            card = next((i for s in current.get("segments", []) for i in s.get("items", [])
                         if i["id"] == row["item"]), None)
            if not card or current.get("archived") or not editable(card):
                return self.finish(row)
            if row["proof"] and self.proof(booth, card) == row["proof"]:
                return self.finish(row)
            if "placeholder" not in card or card.get("libraryCategory") != row["category"] or card.get("sequenceId"):
                return self.finish(row, "changed")
            data = json.loads(row["selection"])
            data.update(action="assign" if "key" in data else "attach", epoch=epoch, doc=doc, kind=kind,
                        revision=str(current.get("revision", 0)), item=row["item"])
            await apply_materials(self.plan, row["account"], booth, client, data, lambda: self.guard(row),
                                  placement=row, snapshot=snapshot)
            self.finish(row)
            self.plan.library.request(booth)
        except (web.HTTPTooManyRequests, web.HTTPServiceUnavailable, web.HTTPConflict):
            pass
        except web.HTTPException:
            self.finish(row, "import")
        except Exception as exc:
            logging.warning("myPlan placement delayed (%s)", type(exc).__name__)
        finally:
            self.committing.discard(token)

    async def close(self):
        tasks = list(self.jobs.values())
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
