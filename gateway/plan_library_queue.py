"""Library writes survive a gateway restart, separately from the rundowns using them."""

import json
import logging
import secrets
import time

from aiohttp import web

from plan_preparation import bibles_loading, lyric_boxes, sections_of, slides_of
from plan_languages import lyric_codes, supported


class TitleConflict(Exception):
    pass


class LibraryQueue:
    def __init__(self, plan):
        self.plan, self.db, self.gateway = plan, plan.db, plan.gateway
        self.sending = set()
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_library_queue (
                booth TEXT NOT NULL REFERENCES booths(id) ON DELETE CASCADE,
                item TEXT NOT NULL, account TEXT NOT NULL, token TEXT NOT NULL,
                base TEXT NOT NULL, doc TEXT NOT NULL, passage TEXT NOT NULL,
                issue TEXT NOT NULL DEFAULT '', updated INTEGER NOT NULL,
                PRIMARY KEY(booth, item));
            CREATE TABLE IF NOT EXISTS plan_passage_links (
                booth TEXT NOT NULL REFERENCES booths(id) ON DELETE CASCADE,
                item TEXT NOT NULL, target TEXT NOT NULL, PRIMARY KEY(booth, item));
        """)

    @staticmethod
    def words(doc):
        """Only the editable words, section IDs and language choices go in the server copy."""
        copy = {k: doc[k] for k in ("id", "library", "name")}
        if doc.get("arrangements"):
            copy["arrangements"] = sections_of(doc)["arrangements"]
        if doc.get("selectedArrangement"):
            copy["selectedArrangement"] = doc["selectedArrangement"]
        copy["groups"] = []
        for g in doc.get("groups", []):
            group = {"id": g["id"], "name": g.get("name", ""), "slides": []}
            for slide in g.get("slides", []):
                entry = {"id": slide["id"], "enabled": bool(slide.get("enabled")), "elements": [
                    {"text": {"text": box.get("text", "")}} for box in lyric_boxes(slide).values()]}
                if pair := slide.get("lyricLanguages"):
                    entry["lyricLanguages"] = {k: pair[k] for k in (
                        "source", "primary", "translations", "continuationOf", "pairsPerSlide") if k in pair}
                group["slides"].append(entry)
            copy["groups"].append(group)
        return copy

    def get(self, booth, item):
        return self.db.execute("SELECT * FROM plan_library_queue WHERE booth=? AND item=?", (booth, item)).fetchone()

    def entries(self, booth):
        return self.db.execute("SELECT * FROM plan_library_queue WHERE booth=? ORDER BY updated,rowid", (booth,))

    @staticmethod
    def summary(row, doc):
        item = {k: doc[k] for k in ("id", "name", "library")}
        item.update(queued=True, savedSlides=True, revision=row["token"])
        if not row["passage"]:
            item["savedLyrics"] = True
        if row["issue"]:
            item["libraryIssue"] = row["issue"]
        return item

    def include(self, booth, snapshot, *, resolving=False):
        # Never mutate the actual booth snapshot, even when two requests share a read.
        items = {p["id"]: p for p in snapshot.get("presentations", [])}
        if resolving:
            aliases = self.db.execute("SELECT item,target FROM plan_passage_links WHERE booth=?", (booth,))
            for alias, target in aliases:
                if target in items and items[target].get("library") == "Ayat":
                    items.setdefault(alias, items[target] | {"id": alias, "targetId": target})
        for row in self.entries(booth):
            items[row["item"]] = self.summary(row, json.loads(row["doc"]))
        return snapshot | {"presentations": list(items.values())}

    @staticmethod
    def preview(row):
        doc = json.loads(row["doc"])
        return {"title": doc["name"], "revision": row["token"], "slides": slides_of(doc),
                "screens": [], **sections_of(doc)}

    def search(self, booth, query, hits):
        term, pending, changed = query.casefold(), [], set()
        for row in self.entries(booth):
            changed.add(row["item"])
            slides = self.preview(row)["slides"]
            line = next((line for s in slides for line in s["text"].splitlines() if term in line.casefold()), "")
            if line:
                pending.append({"id": row["item"], "line": line[:240], "slides": len(slides)})
        return (pending + [hit for hit in hits if hit["id"] not in changed])[:80]

    def needed(self, booth, edit):
        document = edit.get("replace")
        if not isinstance(document, dict) or not isinstance(document.get("segments"), list):
            return False
        waiting = {row["item"] for row in self.entries(booth)}
        return bool(waiting) and any(
            ident in waiting for segment in document["segments"]
            if isinstance(segment, dict) and isinstance(segment.get("items"), list)
            for card in segment["items"] if isinstance(card, dict) and isinstance(card.get("presentation"), dict)
            and isinstance(ident := card["presentation"].get("presentationId"), str))

    def save(self, booth, account, doc, *, base="", passage=None, prior=None):
        self.plan.paired(booth, account)
        item = doc["id"]
        existing = self.get(booth, item)
        if existing and existing["account"] == account and json.loads(existing["doc"]) == doc and not existing["issue"]:
            return self.summary(existing, doc)
        if (booth, item) in self.sending or existing != prior:
            raise web.HTTPConflict(text="The library version changed. Copy your lyrics before reopening the song.")
        if not existing and self.db.execute("SELECT count(*) FROM plan_library_queue WHERE booth=?", (booth,)).fetchone()[0] >= 500:
            raise web.HTTPConflict(text="Connect the booth to receive queued library items.")
        token = str(1 + secrets.randbelow(2**52))
        with self.db:
            self.db.execute("""INSERT OR REPLACE INTO plan_library_queue
                (booth,item,account,token,base,doc,passage,updated) VALUES (?,?,?,?,?,?,?,?)""",
                (booth, item, account, token, base, json.dumps(doc, ensure_ascii=False),
                 json.dumps(passage) if passage else "", int(time.time())))
        self.gateway.plans_changed(booth)
        return self.summary(self.get(booth, item), doc)

    def authorized(self, row):
        booth = row["booth"]
        if self.plan.speakers.live(booth) or self.gateway.stopping:
            raise web.HTTPServiceUnavailable()
        self.plan.paired(booth, row["account"])
        if not self.db.execute("""SELECT 1 FROM plan_library_queue q JOIN plan_access a
                ON a.church||':'||a.member=q.account WHERE q.booth=? AND q.item=? AND q.token=?
                AND q.issue='' AND a.church=?""", (booth, row["item"], row["token"], self.plan.church)).fetchone():
            raise web.HTTPForbidden()

    def finish(self, row, *, issue="", target=""):
        booth, item = row["booth"], row["item"]
        key = (booth, item, row["token"])
        with self.db:
            if issue:
                self.db.execute("UPDATE plan_library_queue SET issue=? WHERE booth=? AND item=? AND token=?",
                                (issue, *key))
            else:
                removed = self.db.execute("DELETE FROM plan_library_queue WHERE booth=? AND item=? AND token=?", key)
                if removed.rowcount and target and target != item:
                    self.db.execute("INSERT OR REPLACE INTO plan_passage_links VALUES (?,?,?)", (booth, item, target))
        self.gateway.plans_changed(booth)

    async def exchange(self, row, action, *, epoch=None):
        def checked(snapshot):
            self.authorized(row)
            return action(snapshot) if callable(action) else action
        return await self.gateway.plan_exchange(row["booth"], ("myPlan", "", ""), checked,
                                                expected_epoch=epoch, limit=24)

    async def deliver_song(self, row, doc):
        item = row["item"]
        declared = set(doc.pop("_deletedSlideIds", ()))
        doc.pop("_protectedSlideIds", None)
        deleted = []
        result, epoch = await self.exchange(row, {"getPresentation": {"id": item}})
        stored = result.get("presentation", {})
        original = stored.get("presentation")
        if original:
            if (original.get("id") != item or original.get("library") not in ("Song", "SING")
                    or not self.plan.can_edit_lyrics(row["booth"], original)):
                return self.finish(row, issue="changed")
            if self.words(original) == self.words(doc):
                # The last receipt may have been lost after the booth committed.
                return self.finish(row)
            if self.plan.fingerprint(original) != row["base"]:
                return self.finish(row, issue="changed")
            features = self.gateway.plan_features.get(row["booth"], ())
            # Only edits with an exact merge declaration enter the queue. The
            # fingerprint above binds the saved result to that same source.
            missing = self.plan.merged_slide_ids(original, doc)
            deleted = [key for key in missing if key in declared]
            self.plan.check_lyric_edits(original, doc, allow_add="lyricStructure" in features,
                                       allow_merge="lyricMerge" in features and "lyricEdits" in features,
                                       merged_ids=[key for key in missing if key not in declared],
                                       allow_delete="lyricDelete" in features and "lyricEdits" in features,
                                       deleted_ids=deleted)
            doc = original | doc
        elif result.get("error", {}).get("code") not in ("ERROR_CODE_NOT_FOUND", 3):
            raise web.HTTPServiceUnavailable()
        elif row["base"]:
            return self.finish(row, issue="missing")

        def update(snapshot):
            presentations = snapshot.get("presentations", [])
            if not original:
                if any(p["id"] == item for p in presentations):
                    raise web.HTTPServiceUnavailable()
                if self.plan.duplicate_song(doc, presentations):
                    raise TitleConflict()
            if snapshot.get("planProtocol", 0) < 41 and any(
                    s.get("lyricLanguages") for g in doc["groups"] for s in g["slides"]):
                raise web.HTTPServiceUnavailable()
            if not supported(snapshot, *lyric_codes(doc["groups"])):
                raise web.HTTPServiceUnavailable()
            return self.plan.song_update(row["booth"], doc, stored.get("revision", 0), deleted_ids=deleted)
        try:
            result, _ = await self.exchange(row, update, epoch=epoch)
        except TitleConflict:
            return self.finish(row, issue="title")
        if "done" in result:
            self.finish(row)
        elif result.get("error", {}).get("code") != "ERROR_CODE_STALE_REVISION":
            self.finish(row, issue="declined")

    async def deliver_passage(self, row, doc):
        args = json.loads(row["passage"])
        seen = []

        def prepare(snapshot):
            seen.extend(p["id"] for p in snapshot.get("presentations", [])
                        if p.get("library") == "Ayat" and p.get("name") == doc["name"])
            return {"makeScripture": args | {"preview": True}}

        result, epoch = await self.exchange(row, prepare)
        if bibles_loading(result):
            # Leave this item and its dependent cards pending for the next sync tick.
            raise web.HTTPServiceUnavailable()
        preview = result.get("presentation", {}).get("presentation", {})
        def verse_text(value):
            # A different screen can add line breaks and move the citation.
            return "".join(word for group in value.get("groups", []) for slide in group.get("slides", [])
                           for box in slide.get("elements", [])[:1]
                           for word in box.get("text", {}).get("text", "").split())

        if (not preview or preview.get("bibleReference") != doc.get("bibleReference")
                or verse_text(doc) != verse_text(preview)):
            return self.finish(row, issue="passage")
        # The booth owns the typography and slide breaks. Reuse an exact match, also after a lost ACK.
        expected = slides_of(preview)
        for ident in seen:
            other, _ = await self.exchange(row, {"getPresentation": {"id": ident}}, epoch=epoch)
            current = other.get("presentation", {}).get("presentation", {})
            if (current.get("library") == "Ayat" and current.get("id") == ident
                    and current.get("bibleReference") == doc["bibleReference"] and slides_of(current) == expected):
                return self.finish(row, target=ident)

        def save(snapshot):
            if seen != [p["id"] for p in snapshot.get("presentations", [])
                        if p.get("library") == "Ayat" and p.get("name") == doc["name"]]:
                raise web.HTTPServiceUnavailable()
            return {"makeScripture": args | {"preview": False}}

        result, _ = await self.exchange(row, save, epoch=epoch)
        if bibles_loading(result):
            raise web.HTTPServiceUnavailable()
        saved = result.get("presentation", {}).get("presentation", {})
        if (saved.get("id") and saved.get("library") == "Ayat" and saved.get("bibleReference") == doc["bibleReference"]
                and verse_text(saved) == verse_text(doc)):
            self.finish(row, target=saved["id"])
        else:
            self.finish(row, issue="passage")

    async def dispatch(self, booth):
        if self.plan.speakers.live(booth):
            return
        rows = self.db.execute("""SELECT * FROM plan_library_queue WHERE booth=? AND issue=''
            ORDER BY passage<>'',updated,rowid LIMIT 4""", (booth,)).fetchall()
        for row in rows:
            key = (booth, row["item"])
            if key in self.sending or self.gateway.plan_waiters.get(booth):
                break
            self.sending.add(key)
            try:
                self.authorized(row)
                doc = json.loads(row["doc"])
                if row["passage"]:
                    await self.deliver_passage(row, doc)
                else:
                    await self.deliver_song(row, doc)
                self.plan.library.request(booth)
            except (web.HTTPTooManyRequests, web.HTTPServiceUnavailable, web.HTTPConflict):
                break
            except (web.HTTPNotFound, web.HTTPForbidden):
                self.finish(row, issue="access")
            except web.HTTPException:
                self.finish(row, issue="declined")
            except Exception as exc:
                logging.warning("myPlan library transfer deferred (%s)", type(exc).__name__)
                break
            finally:
                self.sending.discard(key)
