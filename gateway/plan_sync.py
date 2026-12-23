"""Off-air file queue. Only receipts and committed card revisions change readiness."""

import asyncio


class FileSync:
    def __init__(self, plan):
        self.plan, self.gateway, self.db = plan, plan.gateway, plan.db
        self.sent = {}
        self.jobs = {}
        self.activity = {}
        self.wake = asyncio.Event()
        self.deferred = set()

    def queue(self, booth):
        # One outline per destination. Keep even a verified file here until
        # its exact placement is committed or the PIC cancels the selection.
        cards = {}
        active = self.plan.assets.inflight.get(booth, ())[1:]
        for row in self.db.execute("""
            SELECT a.document,a.item,a.name,a.id,a.blob,a.bytes,r.confirmed FROM plan_assets a
            LEFT JOIN plan_asset_receipts r ON r.id=a.id AND r.version=a.blob
            WHERE a.booth=? AND coalesce(r.confirmed,0)<=0
                AND NOT EXISTS (SELECT 1 FROM plan_upload_parts p WHERE p.version=a.blob)
            ORDER BY a.changed,a.id""", (booth,)):
            key = row["document"], row["item"]
            old = cards.get(key, {})
            count = old.get("count", 0) + 1
            current = active == (row["id"], row["blob"])
            if old and not current and not (old["retrying"] and not row["confirmed"]):
                old["count"] = count
                continue
            cards[key] = dict(documentId=key[0], itemId=key[1], name=row["name"], count=count,
                              id=row["id"], version=row["blob"], bytes=row["bytes"],
                              retrying=bool(row["confirmed"]) and not current)
        for row in self.db.execute("""SELECT document,item,name FROM plan_placements
                WHERE booth=? AND issue='' ORDER BY rowid""", (booth,)):
            key = row["document"], row["item"]
            card = cards.setdefault(key, dict(documentId=key[0], itemId=key[1], name=row["name"],
                                              count=1, received=True))
            card["selected"] = True
        return list(cards.values())

    def enabled(self, booth):
        return "planSync" in self.gateway.plan_features.get(booth, ())

    async def announce(self, booth, control):
        if not self.enabled(booth) or self.gateway.controls.get(booth) is not control:
            return
        rows = self.queue(booth)
        if self.sent.get(booth) == rows:
            return
        self.sent[booth] = rows
        try:
            await control.send_json({"event": "plan_sync", "files": rows})
        except (RuntimeError, ConnectionError):
            self.sent.pop(booth, None)

    def changed(self, booth):
        # Coalesce edits, releases and receipts. Never wait for a browser or
        # a slow booth from a document write or the Live command handler.
        if booth in self.jobs or not self.enabled(booth):
            return

        async def notify():
            await asyncio.sleep(.08)
            self.jobs.pop(booth, None)
            control = self.gateway.controls.get(booth)
            if control and self.gateway.booth(booth)["enabled"]:
                await self.announce(booth, control)

        self.jobs[booth] = asyncio.create_task(notify())

    def reset(self, booth):
        self.sent.pop(booth, None)
        self.activity.pop(booth, None)
        self.deferred.discard(booth)
        if task := self.jobs.pop(booth, None):
            task.cancel()

    def progress(self, booth, rows):
        # No agent-provided filename, path, digest or session data is forwarded.
        if not self.enabled(booth) or not isinstance(rows, list) or len(rows) > 2:
            return
        result = {}
        for row in rows:
            if not isinstance(row, dict):
                continue
            ident, version, copied = row.get("id"), row.get("version"), row.get("transferred")
            if (type(copied) is not int or copied < 0 or not isinstance(ident, str)
                    or not isinstance(version, str) or max(len(ident), len(version)) > 128):
                continue
            if row.get("outgoing") is True:
                source = self.db.execute("""SELECT name,bytes FROM plan_originals
                    WHERE booth=? AND source=? AND digest=? AND blob IS NULL""",
                    (booth, ident, version)).fetchone()
                if source and copied <= source["bytes"]:
                    result["upload"] = dict(name=source["name"], bytes=source["bytes"], transferred=copied)
            elif self.plan.assets.inflight.get(booth, ())[1:] == (ident, version):
                source = self.db.execute("SELECT bytes FROM plan_assets WHERE booth=? AND id=? AND blob=?",
                                         (booth, ident, version)).fetchone()
                if source and copied <= source["bytes"]:
                    result["download"] = dict(id=ident, version=version, transferred=copied)
        self.activity[booth] = result

    async def close(self):
        tasks = list(self.jobs.values())
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
