"""Keep the PIC catalogue and song text available between booth sessions."""

import asyncio
import json
import logging
import time
from itertools import chain

from aiohttp import web

from plan_preparation import sections_of, slides_of
from plan_library_queue import LibraryQueue
from plan_materials import media_shelf, public_shelf
from plan_originals import media_source


def text_version(item):
    # The snapshot already indexes all titles. Only fetch text, never download decks or media here.
    if item.get("library") in ("Song", "SING", "Ayat", "Ayat Alkitab", "Bible passage", "Liturgi", "Liturgy", "Teks rundown") and item.get("revision"):
        return str(item["revision"]), item.get("name", "")


class PlanLibrary:
    def __init__(self, plan):
        self.plan, self.db, self.gateway = plan, plan.db, plan.gateway
        self.db.execute("""CREATE TABLE IF NOT EXISTS plan_song_previews (
            booth TEXT NOT NULL REFERENCES booths(id) ON DELETE CASCADE,
            item TEXT NOT NULL, epoch TEXT NOT NULL, revision TEXT NOT NULL, title TEXT NOT NULL,
            preview TEXT NOT NULL, lyrics TEXT NOT NULL, PRIMARY KEY(booth, item))""")
        self.db.execute("""CREATE TABLE IF NOT EXISTS plan_media_catalog (
            booth TEXT PRIMARY KEY REFERENCES booths(id) ON DELETE CASCADE, assets TEXT NOT NULL)""")
        self.queue = LibraryQueue(plan)
        self.jobs = {}
        self.transfers = {}
        self.dirty = set()
        self.skipped = {}

    def media(self, booth):
        row = self.db.execute("SELECT assets FROM plan_media_catalog WHERE booth=?", (booth,)).fetchone()
        return json.loads(row[0]) if row else []

    def remember_media(self, booth, result):
        if "mediaShelf" not in result:
            return
        assets = media_shelf(self.gateway, booth, result)
        items = public_shelf(assets)
        for item in items:
            item["source"] = media_source(assets[item["key"]]["path"])
        if self.media(booth) != items:
            with self.db:
                self.db.execute("INSERT OR REPLACE INTO plan_media_catalog VALUES (?,?)", (booth, json.dumps(items)))
            self.gateway.plans_changed(booth)

    def cached(self, booth):
        row = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
        return json.loads(row["payload"]) if row else {}

    def versions(self, booth):
        return {r["item"]: (r["revision"], r["title"]) for r in self.db.execute(
            "SELECT item,revision,title FROM plan_song_previews WHERE booth=?", (booth,))}

    @staticmethod
    def apply_change(snapshot, event):
        for kind in ("rundown", "template"):
            change = event.get(kind + "Changed")
            if not change or not change.get("id"):
                continue
            docs = snapshot.setdefault(kind + "s", [])
            doc = change.get(kind)
            if doc and doc.get("id") != change["id"]:
                return False
            index = next((i for i, item in enumerate(docs) if item["id"] == change["id"]), len(docs))
            docs[index:index + 1] = [doc] if doc else []
            return True
        return False

    def remember(self, booth, snapshot, epoch):
        """Both a foreground read and a background read replace the same catalogue."""
        data = {key: snapshot.get(key, []) for key in ("templates", "rundowns", "presentations")}
        data.update(epoch=epoch, planProtocol=snapshot.get("planProtocol", 0),
                    planCategories=snapshot.get("planCategories", False),
                    features=sorted(self.gateway.plan_features.get(booth, ())))
        now = int(time.time())
        songs = {p["id"]: version for p in data["presentations"] if (version := text_version(p))}
        with self.db:
            # A restarted core can reuse a revision number for different lyrics.
            self.db.execute("DELETE FROM plan_song_previews WHERE booth=? AND epoch<>?", (booth, epoch))
            known = self.versions(booth)
            self.db.execute("INSERT OR REPLACE INTO plan_snapshots VALUES (?,?,?)", (booth, json.dumps(data), now))
            self.db.executemany("DELETE FROM plan_song_previews WHERE booth=? AND item=?",
                                ((booth, key) for key, pair in known.items() if songs.get(key) != pair))
        self.plan.speakers.link_pending_decks(booth, data)
        missing = {key: pair for key, pair in songs.items() if known.get(key) != pair}
        return data, now, missing

    def mark_saved(self, booth, data):
        known = {r["item"]: r for r in self.db.execute("""SELECT item,revision,title,
            json_type(preview,'$.song') AS editable FROM plan_song_previews WHERE booth=?""", (booth,))}
        for item in data.get("presentations", []):
            row = known.get(item.get("id"))
            if row and (row["revision"], row["title"]) == text_version(item):
                item["savedSlides"] = True
                if row["editable"]:
                    item["savedLyrics"] = True

    def song(self, booth, ident):
        row = self.db.execute("SELECT * FROM plan_song_previews WHERE booth=? AND item=?", (booth, ident)).fetchone()
        preview = json.loads(row["preview"]) if row else {}
        if not preview.get("song"):
            raise web.HTTPNotFound(text="Connect the booth once to load these lyrics.")
        return ({"presentation": preview["song"], "revision": row["revision"]},
                row["epoch"], preview["base"])

    def preview(self, booth, ident):
        row = self.db.execute("SELECT preview FROM plan_song_previews WHERE booth=? AND item=?", (booth, ident)).fetchone()
        if not row:
            raise web.HTTPNotFound(text="No saved slides for this song.")
        data = json.loads(row["preview"])
        data.pop("song", None)
        data.pop("base", None)
        return data

    def match_song(self, booth, draft, title, songs):
        """The shared worker has no booth library. Offer only a unique match
        in the synchronized catalogue, with the card's repeats in saved IDs."""
        def words(preview):
            lines = [s["text"] for s in preview["slides"]]
            sections = {g["id"]: " ".join(" ".join(lines[g["start"]:g["start"] + g["count"]]).casefold().split())
                        for g in preview["groups"]}
            order = next((a["groups"] for a in preview["arrangements"]
                          if a["id"] == preview["selectedArrangement"]), None) or list(sections)
            return sections, order, " ".join(sections.get(k, "") for k in order).strip()

        source, order, text = words({"slides": slides_of(draft), **sections_of(draft)})
        if not text:
            return
        pending = {row["item"]: self.queue.preview(row) for row in self.queue.entries(booth) if not row["passage"]}
        rows = self.db.execute("""SELECT item,preview FROM plan_song_previews
                                WHERE booth=? AND instr(lyrics,?)>0""", (booth, text.split()[0]))
        candidates = ((row["item"], json.loads(row["preview"])) for row in rows if row["item"] not in pending)
        exact, reordered = [], []
        for key, preview in chain(pending.items(), candidates):
            if key not in songs or title.strip() and songs[key].strip().casefold() != title.strip().casefold():
                continue
            parts, _, saved = words(preview)
            item = {"presentation": {"id": key, "name": songs[key], "library": "Song", "groups": []}, "fromLibrary": True}
            if saved == text:
                exact.append(item)
                if len(exact) > 1:
                    return
            elif (len(source) >= 2 and len(parts) == len(source) == len(set(source.values()))
                  and all(source.values()) and set(parts.values()) == set(source.values()) and all(k in source for k in order)):
                by_text = {v: k for k, v in parts.items()}
                reordered.append(item | {"itemGroupOrder": [by_text[source[k]] for k in order]})
        matches = exact or reordered
        if len(matches) == 1:
            return matches[0]

    def search(self, booth, query):
        term = query.casefold()
        hits = []
        for row in self.db.execute("""SELECT item,preview FROM plan_song_previews
                WHERE booth=? AND instr(lyrics,?)>0 ORDER BY title,item LIMIT 80""", (booth, term)):
            slides = json.loads(row["preview"])["slides"]
            line = next((line for slide in slides for line in slide["text"].splitlines()
                         if term in line.casefold()), "")
            hits.append({"id": row["item"], "line": line[:240], "slides": len(slides)})
        return self.queue.search(booth, query, hits)

    def permitted(self, booth):
        return self.db.execute("""SELECT 1 FROM pairings p JOIN booths b ON p.booth=b.id
            JOIN plan_access a ON p.account=a.church||':'||a.member
            WHERE b.id=? AND b.enabled AND a.church=? LIMIT 1""", (booth, self.plan.church)).fetchone()

    def request(self, booth):
        # Only real booth changes and pairing schedule reads. A PIC need not open myPlan.
        self.skipped[booth] = set()
        self.dirty.add(booth)
        if booth not in self.jobs:
            self.jobs[booth] = asyncio.create_task(self.sync(booth))

    async def sync(self, booth):
        delay = .35
        try:
            while booth in self.dirty and not self.gateway.stopping:
                await asyncio.sleep(delay)
                if booth not in self.gateway.controls or not self.permitted(booth):
                    return
                if self.plan.speakers.live(booth) or booth in self.gateway.plan_locks:
                    delay = 2
                    continue
                self.dirty.discard(booth)
                try:
                    more = await self.gateway.plan_exchange(booth, ("myPlan", "", ""), self, limit=3)
                    delay = .35
                except (web.HTTPTooManyRequests, web.HTTPServiceUnavailable):
                    more, delay = True, min(30, delay * 2 + 1)
                if more:
                    self.dirty.add(booth)
        except Exception as error:
            logging.warning("Could not refresh the myPlan library (%s)", type(error).__name__)
        finally:
            self.jobs.pop(booth, None)
            self.skipped.pop(booth, None)
            self.dirty.discard(booth)

    def dispatch(self, online):
        # A slow or reconnecting PC must not hold up a different booth's rundown.
        for booth in online:
            if booth not in self.transfers and self.db.execute(
                    "SELECT 1 FROM plan_library_queue WHERE booth=? AND issue='' LIMIT 1", (booth,)).fetchone():
                task = asyncio.create_task(self.queue.dispatch(booth))
                self.transfers[booth] = task
                task.add_done_callback(lambda _, key=booth: self.transfers.pop(key, None))

    async def close(self):
        tasks = [*self.jobs.values(), *self.transfers.values()]
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)

    async def read(self, booth, control, snapshot, epoch, read_song):
        """Read changed library text over one short preparation connection. Yield to PIC work."""
        def active():
            return (self.gateway.controls.get(booth) is control and not control.closed and self.permitted(booth)
                    and not self.plan.speakers.live(booth) and not self.gateway.stopping)

        if not active():
            return True
        _, _, missing = self.remember(booth, snapshot, epoch)
        categories = {p["id"]: p.get("library") for p in snapshot.get("presentations", [])}
        started = time.monotonic()
        # If a song cannot be read, don't starve the rest of a large library.
        skipped = self.skipped.setdefault(booth, set())
        queued = ((key, pair) for key, pair in missing.items() if (key, pair) not in skipped)
        for n, (ident, version) in enumerate(queued, 1):
            if (n > 16 or time.monotonic() - started > 1 or self.gateway.plan_waiters.get(booth)
                    or booth in self.dirty or not active()):
                return True
            result = await read_song(ident, n)
            if not active() or booth in self.dirty:
                return True
            doc = result.get("presentation", {})
            imported = categories[ident] == "Liturgi" and doc.get("library") in ("Ayat", "Others") and "bibleReference" not in doc
            if (doc.get("id") != ident or not imported and doc.get("library") != categories[ident]
                    or (str(result.get("revision")), doc.get("name", "")) != version):
                skipped.add((ident, version))
                continue
            # Never persist the full document (local paths, speaker notes, automation or media).
            try:
                preview = {"title": version[1], "revision": version[0], "slides": slides_of(doc),
                           "screens": [], **sections_of(doc)}
                if doc["library"] in ("Song", "SING") and self.plan.can_edit_lyrics(booth, doc):
                    preview["song"] = self.queue.words(doc)
                    protected = self.plan.protected_slide_ids(doc)
                    if protected:
                        preview["song"]["_protectedSlideIds"] = protected
                    preview["base"] = self.plan.fingerprint(doc)
            except (AttributeError, KeyError, StopIteration, TypeError, ValueError):
                skipped.add((ident, version))
                continue
            payload = json.dumps(preview, ensure_ascii=False)
            if "song" in preview and len(payload.encode()) > 512 * 1024:
                del preview["song"], preview["base"]
                payload = json.dumps(preview, ensure_ascii=False)
            if not preview["slides"] or len(payload.encode()) > 512 * 1024:
                skipped.add((ident, version))
                continue
            lyrics = "\n".join(s["text"] for s in preview["slides"]).casefold()
            with self.db:
                self.db.execute("INSERT OR REPLACE INTO plan_song_previews VALUES (?,?,?,?,?,?,?)",
                                (booth, ident, epoch, *version, payload, lyrics))
        return False
