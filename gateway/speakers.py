"""Account-free speaker invitations. Only the booth determines live control."""
import asyncio
import hashlib
import json
import re
import secrets
import time
from urllib.parse import urlsplit

from aiohttp import web
from access import object_body
from speaker_push import ReadyPush
from plan_assets import MAX_IMAGE_SLIDES, NO_STORE, card_category, upload_name
from slide_order import deck_id, match_pages
from plan_preparation import public_canva_link


def reply(value, status=200):
    return web.json_response(value, status=status, headers=NO_STORE)


class Speakers:
    # A booth reconnect usually takes less than one 10-second profile interval.
    RECONNECT_GRACE = 12
    HOME_WAIT = 8

    def __init__(self, plan):
        self.plan = plan
        self.gateway, self.db = plan.gateway, plan.db
        self.gateway.remote.speakers = self
        self.jobs = {}
        self.updates = {}
        self.playback = {}
        self.services = {}
        self.service_plans = {}
        self.release_timers = {}
        self.home_watchers = {}
        self.connections = {}
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_live_rundown (
                booth TEXT PRIMARY KEY REFERENCES booths(id), document TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS plan_speakers (
                code TEXT PRIMARY KEY, booth TEXT NOT NULL REFERENCES booths(id), document TEXT NOT NULL,
                item TEXT NOT NULL, canva TEXT NOT NULL DEFAULT '', minutes INT,
                UNIQUE(booth,document,item));
            CREATE TABLE IF NOT EXISTS speaker_devices (
                device TEXT NOT NULL, code TEXT NOT NULL REFERENCES plan_speakers(code) ON DELETE CASCADE,
                PRIMARY KEY(device,code));
            CREATE TABLE IF NOT EXISTS speaker_upload_scopes (
                device TEXT NOT NULL, code TEXT NOT NULL, nonce TEXT NOT NULL,
                PRIMARY KEY(device,code),
                FOREIGN KEY(device,code) REFERENCES speaker_devices(device,code) ON DELETE CASCADE);
            CREATE TABLE IF NOT EXISTS presentation_devices (
                device TEXT NOT NULL, code TEXT NOT NULL REFERENCES canva_remotes(code) ON DELETE CASCADE,
                document TEXT NOT NULL, item TEXT NOT NULL, finished INTEGER NOT NULL DEFAULT 0,
                PRIMARY KEY(device,code));
            CREATE TABLE IF NOT EXISTS speaker_codes (
                code TEXT PRIMARY KEY REFERENCES plan_speakers(code) ON DELETE CASCADE,
                expires INTEGER NOT NULL, finished INTEGER NOT NULL DEFAULT 0);
            INSERT OR IGNORE INTO speaker_codes(code,expires) SELECT code, strftime('%s','now','+30 days') FROM plan_speakers;
            CREATE TABLE IF NOT EXISTS plan_speaker_files (
                code TEXT NOT NULL, asset TEXT NOT NULL, version TEXT NOT NULL, after_page INT,
                PRIMARY KEY(code,asset));
            CREATE TABLE IF NOT EXISTS plan_upload_parts (
                code TEXT, batch TEXT, slot INT, total INT, version TEXT UNIQUE,
                PRIMARY KEY(code,slot));
            CREATE TABLE IF NOT EXISTS plan_slide_sources (
                code TEXT, deck TEXT, pages TEXT, PRIMARY KEY(code,deck));
            CREATE TABLE IF NOT EXISTS plan_revisions (
                code TEXT PRIMARY KEY, previous TEXT, target TEXT);
            CREATE TABLE IF NOT EXISTS plan_anchor_updates (
                code TEXT PRIMARY KEY, pages TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS plan_clip_choices (
                version TEXT PRIMARY KEY, reference INT DEFAULT 0);
            CREATE TRIGGER IF NOT EXISTS clear_part AFTER DELETE ON plan_assets
                BEGIN DELETE FROM plan_upload_parts WHERE version=OLD.blob;
                      DELETE FROM plan_clip_choices WHERE version=OLD.blob; END;
            CREATE TRIGGER IF NOT EXISTS speaker_delete AFTER DELETE ON plan_assets
                BEGIN DELETE FROM plan_speaker_files WHERE asset=OLD.id; END;
        """)
        self.push = ReadyPush(self)
        self.demo = None

    def live(self, booth):
        saved = self.db.execute("SELECT document FROM plan_live_rundown WHERE booth=?", (booth,)).fetchone()
        return saved[0] if saved else ""

    def cancel_release(self, booth):
        timer = self.release_timers.pop(booth, None)
        if timer:
            timer.cancel()

    def disconnected(self, booth):
        self.service(booth, {})
        self.video(booth, {})
        self.cancel_release(booth)
        document = self.live(booth)
        if document and not self.gateway.stopping:
            self.release_timers[booth] = asyncio.get_running_loop().call_later(
                self.RECONNECT_GRACE, self.release_offline, booth, document)

    def release_offline(self, booth, document):
        self.release_timers.pop(booth, None)
        # Never use stale slide telemetry as evidence of a disconnected booth.
        if not self.gateway.stopping and booth not in self.gateway.controls and self.live(booth) == document:
            self.set_live(booth, "", finished=False)

    async def restore_locks(self, _):
        # A gateway restart also drops control sockets. Let booths reclaim their run.
        for booth, in self.db.execute("SELECT booth FROM plan_live_rundown WHERE document!=''"):
            self.disconnected(booth)

    def set_live(self, booth, document, *, finished=True):
        if not isinstance(document, str) or len(document) > 256:
            return
        self.cancel_release(booth)
        previous = self.live(booth)
        if previous == document:
            return
        self.services.pop(booth, None)
        self.service_plans.pop(booth, None)
        self.video(booth, {})
        with self.db:
            self.db.execute("INSERT OR REPLACE INTO plan_live_rundown VALUES (?,?)", (booth, document))
            self.db.execute("""DELETE FROM speaker_upload_scopes WHERE code IN
                (SELECT code FROM plan_speakers WHERE booth=? AND document=?)""", (booth, document))
            # Losing contact reopens the inbox, but does not prove the event ended.
            if finished:
                self.db.execute("""UPDATE speaker_codes SET finished=1 WHERE code IN
                    (SELECT code FROM plan_speakers WHERE booth=? AND document=?)""",(booth,previous))
                self.db.execute("""UPDATE presentation_devices SET finished=(document=?)
                    WHERE document!='' AND document IN (?,?) AND code IN
                    (SELECT code FROM canva_remotes WHERE booth=?)""", (previous,previous,document,booth))
        rows = self.db.execute("SELECT code,document FROM plan_speakers WHERE booth=? AND document IN (?,?)",
                               (booth, previous, document))
        remote = self.gateway.remote
        for code, doc in rows:
            if doc == document:
                if job := self.jobs.pop(code, None):
                    job["task"].cancel()
            elif (room := remote.rooms.get(booth)) and room.speaker == code:
                remote.end(booth)
            if doc == previous:
                self.resume(code)
            for waiter in remote.waiting.get(code, ()):
                waiter.set()
        for watcher in self.home_watchers.get(booth, ()):
            watcher.set()
        self.gateway.plans_changed(booth)

    def links(self, booth):
        return [list(row) for row in self.db.execute(
            "SELECT document,item,code FROM plan_speakers WHERE booth=? AND document=?", (booth, self.live(booth)))]

    def locked(self, row):
        room = self.gateway.remote.rooms.get(row["booth"])
        return self.live(row["booth"]) == row["document"] or bool(room and room.speaker == row["code"])

    def service(self, booth, data):
        """A lost position does not end a connected booth’s Live session."""
        if not data.get("document"):
            if booth in self.services:
                self.services[booth] = (float("-inf"), self.services[booth][1])
            return
        if data["document"] != self.live(booth):
            return
        if not all(isinstance(data.get(k), str) for k in ("item", "segment", "revision")):
            return
        if not all(type(data.get(k)) is int and data[k] >= 0 for k in ("run", "second", "elapsed")):
            return
        if not isinstance(data.get("skipped"), list) or not all(isinstance(k, str) for k in data["skipped"]):
            self.services.pop(booth, None)
            return
        sample = {k: data.get(k) for k in ("document", "revision", "run", "segment", "item", "second",
                                           "elapsed", "estimate", "skipped", "stage", "running", "videoRemaining")}
        done = data.get("done")
        if isinstance(done,list) and all(isinstance(i,str) for i in done):
            sample["done"] = done
        # The booth already reports elapsed time per card. Keep the first observation
        # across card changes so late joiners share the segment clock.
        now = time.monotonic()
        stamp, last = self.services.get(booth, (0, None))
        same_run = last and last["run"] == sample["run"]
        if same_run and last["segment"] == sample["segment"]:
            sample["_entry"] = last["_entry"]
        else:
            witnessed = same_run and now - stamp <= 6
            sample["_entry"] = (None if witnessed else sample["item"], now - sample["elapsed"])
        self.services[booth] = (now, sample)
        # Wake the paired phones on a new card, not every tick of the clock.
        if not same_run or now - stamp > 6 or any(last.get(k) != sample.get(k)
                for k in ("revision", "segment", "item", "skipped", "done")):
            for watcher in self.home_watchers.get(booth, ()):
                watcher.set()
            self.push.cue(booth, sample)

    def service_status(self, booth, *, speaker=False):
        doc = self.live(booth)
        if not doc:
            return {}
        stamp, sample = self.services.get(booth, (0, None))
        if not sample or time.monotonic() - stamp > 6 or sample["document"] != doc:
            return {"document":doc, "stale":True, "second":sample and sample["second"]}
        if speaker:
            return sample
        return {k:v for k,v in sample.items() if k not in ("done","videoRemaining","_entry")}

    @staticmethod
    def outline(snapshot, doc):
        # Keep the full cards and IDs inside the gateway. Only share the current card title.
        library = {p["id"]: p for p in snapshot.get("presentations", [])}
        groups = []
        for segment in doc.get("segments", []):
            cards = []
            for card in segment.get("items", []):
                if "stageNote" in card:
                    continue
                ref = card.get("presentation", {})
                source = library.get(ref.get("presentationId"), {})
                kind = card.get("libraryCategory") or source.get("library")
                if kind == "SING":
                    kind = "Song"
                # Match the rundown title without exposing notes, paths, lyrics or future cards.
                names = (card.get("planningTitle"), source.get("name"), ref.get("name"),
                         (card.get("media") or {}).get("name"), card.get("placeholder"), card.get("laptop"), card.get("cue"))
                title = next((v.strip() for v in names if isinstance(v, str) and v.strip()), "")
                cards.append((card["id"], kind, title[:160]))
            if cards:
                groups.append((segment.get("id"), segment.get("name", "")[:120], cards))
        return groups

    @staticmethod
    def segments(groups, item, skipped):
        return [dict(name=name, mine=any(i == item and i not in skipped for i, *_ in cards),
                     skipped=all(i in skipped for i, *_ in cards)) for _, name, cards in groups]

    def standby(self, row):
        booth = row["booth"]
        status = self.service_status(booth, speaker=True)
        if status.get("document") != row["document"] or status.get("stale"):
            return {"stale":True}
        key = (status["document"], status["revision"])
        cached = self.service_plans.get(booth)
        if not cached or cached[0] != key:
            snapshot = self.plan.library.cached(booth)
            doc = next((d for d in snapshot.get("rundowns", [])
                if d["id"] == key[0] and str(d.get("revision", "0")) == key[1] and not d.get("archived")), None)
            if not doc:
                return {"stale":True}
            cached = self.service_plans[booth] = key, self.outline(snapshot, doc)
        groups = cached[1]
        skipped = set(status["skipped"])
        for n, (sid, name, cards) in enumerate(groups):
            if sid != status["segment"]:
                continue
            active = next((c for c in cards if c[0] == status["item"]), None)
            if not active or active[0] in skipped:
                break
            segments = self.segments(groups, row["item"], skipped)
            done = set(status.get("done", []))
            for segment, (_, _, items) in zip(segments[:n], groups):
                segment["done"] = all(i in done or i in skipped for i, *_ in items)
            result = {"segments":segments, "current":n}
            # Count playable cards across boundaries, including the one on air.
            # A segment can last half an hour. Its length is not an early cue.
            order = [i for _, _, group in groups[n:] for i, *_ in group if i not in skipped]
            at = order.index(active[0])
            result["getReady"] = row["item"] not in done and row["item"] in order[at+1:at+3]
            future = [s for s in segments[n+1:] if not s["skipped"]]
            for distance, segment in enumerate(future):
                if segment["mine"]:
                    result["before"] = distance
                    result["after"] = (future[distance-1]["name"] if distance else name)
                    break
            remaining = status.get("videoRemaining")
            if type(remaining) is int and remaining > 0:
                result["remaining"] = remaining
            # Use the same sequence through songs, video, speech and other card changes.
            items = [c for c in cards if c[0] not in skipped]
            # After a restart midway through a segment, its start may be unknown.
            first, started = status["_entry"]
            if first is None or first == items[0][0]:
                result["_segment_start"] = started
            kind = "song" if all(c[1] == "Song" for c in items) else "card"
            result["progress"] = {"kind":kind, "number":items.index(active)+1, "total":len(items)}
            if active[2]:
                result["progress"]["title"] = active[2]
            return result
        return {"stale":True}

    def video(self, booth, data):
        clip = data.get("video")
        document = data.get("document")
        # An old service cannot clear the current speaker's cue. A disconnect
        # or the end of a clip still clears it without a document.
        if (document is not None or isinstance(clip, dict)) and document != self.live(booth):
            return
        old_code, prior = self.playback.pop(booth, ("", {}))
        code = ""
        if isinstance(clip, dict):
            code = self.alias(booth, [document, clip.get("root")])
        remote = self.gateway.remote
        cue = {}
        if code:
            cue = {k:clip.get(k) for k in ("playing","duration","elapsed")}
            cue["item"] = clip.get("item")
            if old_code == code and prior.get("item") == cue["item"]:
                cue["next"] = prior.get("next")
            else:
                row = self.db.execute("SELECT * FROM plan_speakers WHERE code=?", (code,)).fetchone()
                order = self.summary(row).get("order", [])
                for i, entry in enumerate(order):
                    if entry.get("video") and entry["card"] == cue["item"]:
                        following = next((s for s in order[i+1:] if not s.get("video")), None)
                        if following:
                            following.pop("card", None)
                            cue["next"] = following
                        break
            self.playback[booth] = code, cue
        for key in {code, old_code} - {""}:
            for waiter in remote.waiting.get(key, ()):
                waiter.set()
        room = remote.rooms.get(booth)
        if room and room.speaker and room.speaker in (code, old_code):
            room.video = json.dumps({"videoCue":cue if room.speaker == code else None})
            for queue in room.viewers.values():
                if not queue.full():
                    queue.put_nowait(room.video)

    def waiting(self, code):
        row = self.db.execute("SELECT * FROM plan_speakers WHERE code=?", (code,)).fetchone()
        if not row:
            return {}
        current, video = self.playback.get(row["booth"], ("", {}))
        result = {"locked":self.locked(row)}
        if current == code and video.get("playing") and result["locked"]:
            status = self.service_status(row["booth"])
            if row["booth"] in self.services and status.get("stale"):
                return {"locked":True, "stale":True}
            result["video"] = {k:v for k,v in video.items() if k != "item"}
            if status.get("item") == video.get("item") and status.get("stage") is not None:
                result["video"]["timer"] = [status["stage"],status["running"]]
        elif result["locked"]:
            result.update(self.standby(row))
        return result

    @staticmethod
    def presentation(snapshot, document, item):
        for doc in snapshot.get("rundowns", []):
            if doc["id"] != document or doc.get("archived"):
                continue
            for segment in doc.get("segments", []):
                for card in segment.get("items", []):
                    if (card["id"] == item and card.get("level") not in (1, "ITEM_LEVEL_TEMPLATE")
                            and card_category(snapshot, card) == "PPT"):
                        return doc, card
        return None, None

    def card(self, keys):
        booth, document, item = keys
        _, card = self.presentation(self.plan.library.cached(booth), document, item)
        if not card:
            raise web.HTTPConflict(text="Select a saved Presentation card in an active rundown.")
        return card

    def alias(self, booth, card):
        if isinstance(card, list) and len(card) == 2 and all(isinstance(s, str) for s in card):
            row = self.db.execute("SELECT code FROM plan_speakers WHERE booth=? AND document=? AND item=?",
                                  (booth, *card)).fetchone()
            if row:
                return row["code"]
        return ""

    def is_invitation(self, code):
        if self.demo and code in self.demo.codes:
            return True
        return self.db.execute("SELECT 1 FROM plan_speakers WHERE code=?", (code,)).fetchone() is not None

    async def invite(self, request):
        account = self.plan.account(self.plan.identity(request))
        keys = tuple(request.match_info[k] for k in ("id", "doc", "item"))
        booth = keys[0]
        self.plan.paired(booth, account)
        self.gateway.spend("invites:" + account, 90, 3600)
        code = self.alias(booth, list(keys[1:]))
        if request.method == "PATCH":
            data = await object_body(request)
            version, reference = data.get("version"), data.get("reference")
            if (not code or self.waiting(code).get("locked") or type(reference) is not bool
                    or not any(f["blob"] == version and f["after_page"] is not None for f in self.files(code))):
                raise web.HTTPConflict()
            with self.db:
                self.db.execute("INSERT OR REPLACE INTO plan_clip_choices VALUES (?,?)", (version, int(reference)))
            self.gateway.plans_changed(booth)
            return reply({"reference":reference})
        if request.method == "DELETE":
            if not code or request.headers.get("If-Match") != code:
                raise web.HTTPConflict()
            with self.db:
                self.discard(code)
                # A booth code explicitly shared as a card invitation must not
                # fall back to a reusable presentation address after revocation.
                self.db.execute("DELETE FROM remote_presentations WHERE code=?", (code,))
                self.db.execute("DELETE FROM presentation_devices WHERE code=?", (code,))
                self.db.execute("UPDATE canva_remotes SET source=? WHERE code=? AND length(source)=64",
                                ("speaker:revoked:"+code,code))
                for table in ("plan_speakers", "plan_slide_sources", "plan_revisions", "plan_anchor_updates"):
                    self.db.execute(f"DELETE FROM {table} WHERE code=?", (code,))
                self.db.execute("DELETE FROM plan_speaker_files WHERE code=?", (code,))
            # The old code stays reserved and can never control another guest's sermon.
            room = self.gateway.remote.rooms.get(booth)
            if room and room.speaker == code:
                room.speaker = ""
                for ws in list(room.viewers):
                    if ws.get("code") == code:
                        await ws.close(code=1008)
            for waiter in self.gateway.remote.waiting.get(code, ()):
                waiter.set()
            if job := self.jobs.pop(code, None):
                job["task"].cancel()
            self.gateway.plans_changed(booth)
            return reply({"closed":True})
        self.card(keys)
        code = self.issue(keys, renew=True)
        return reply({"code":code, "url":f"{self.gateway.origin}/{code}"})

    def issue(self, keys, *, registered="", renew=False):
        """A rundown card has one invitation, whether shared by the booth or PIC."""
        booth, doc, item = keys
        code = self.alias(booth, [doc, item])
        expires = int(time.time()) + 30*86400
        if code:
            # A background booth reconnect is not an explicit renewal.
            if renew:
                with self.db:
                    self.db.execute("UPDATE speaker_codes SET expires=? WHERE code=?", (expires, code))
            return code
        code = registered or self.gateway.remote.assign(booth, "speaker:" + secrets.token_hex(24))
        if not code:
            raise web.HTTPTooManyRequests(text="No speaker links available. Try again later.")
        with self.db:
            self.db.execute("INSERT INTO plan_speakers(code,booth,document,item) VALUES (?,?,?,?)",
                            (code, *keys))
            self.db.execute("""INSERT INTO speaker_codes(code,expires,finished)
                SELECT ?,?,COALESCE(MAX(finished),0) FROM presentation_devices
                WHERE code=? AND document=? AND item=?""", (code, expires, code, doc, item))
            if registered:
                self.db.execute("""INSERT INTO speaker_devices(device,code)
                    SELECT device,code FROM presentation_devices WHERE code=?""", (code,))
                self.db.execute("DELETE FROM presentation_devices WHERE code=?", (code,))
        room = self.gateway.remote.rooms.get(booth)
        if room and room.code == code:
            if room.card == [doc, item] and self.live(booth) == doc:
                room.code, room.speaker = "", code
            else:
                self.gateway.remote.end(booth)
        for waiter in self.gateway.remote.waiting.get(code, ()):
            waiter.set()
        for watcher in self.home_watchers.get(booth, ()):
            watcher.set()
        self.gateway.plans_changed(booth)
        return code

    def register_deck(self, booth, source, presentation, snapshot):
        # Called only for a signed booth registration or a new booth snapshot.
        # A guest entering a code cannot choose a destination for materials.
        remote = self.gateway.remote
        code = remote.lookup(booth, source)
        ids = self.deck_ids(booth, code) if code else set()
        if isinstance(presentation, str) and 0 < len(presentation) <= 256:
            ids.add(presentation)
        matches = self.deck_cards(snapshot, ids, source)
        if len(matches) == 1:
            alias = self.alias(booth, list(matches[0]))
            if alias:
                # myPlan may already have shared this card before it had a file.
                if not code:
                    with self.db:
                        self.db.execute("""UPDATE canva_remotes SET source=?
                            WHERE booth=? AND code=? AND source LIKE 'speaker:%'""", (source, booth, alias))
                remote.bind(booth, alias, presentation)
                return alias
        # Never hand another service the invitation of a reused presentation.
        if code and self.is_invitation(code):
            return ""
        code = code or remote.assign(booth, source)
        remote.bind(booth, code, presentation)
        if not code or len(matches) != 1:
            return code
        doc, item = matches[0]
        if self.db.execute("""SELECT 1 FROM presentation_devices WHERE code=? AND document!=''
                AND (document!=? OR item!=?)""", (code, doc, item)).fetchone():
            return code
        return self.issue((booth, doc, item), registered=code)

    def link_pending_decks(self, booth, snapshot):
        # The booth can announce the presentation before its rundown is saved.
        pending = self.db.execute("""SELECT DISTINCT c.source FROM remote_presentations r
            JOIN canva_remotes c USING(booth,code) LEFT JOIN plan_speakers s USING(code)
            WHERE r.booth=? AND s.code IS NULL""", (booth,)).fetchall()
        for source, in pending:
            self.register_deck(booth, source, None, snapshot)

    def device(self, request):
        # Native clients generate their own 256-bit device secret in secure
        # storage. Never accept a browser cookie as a native credential.
        if "Authorization" in request.headers:
            match = re.fullmatch(r"Bearer ([0-9a-f]{64})", request.headers["Authorization"])
            if not match:
                raise web.HTTPUnauthorized()
            return self.gateway.digest("speaker-app", "", match[1])
        token = request.cookies.get("mp_remote", "")
        if not re.fullmatch(r"[A-Za-z0-9_-]{43}", token):
            return ""
        return self.gateway.digest("speaker-device", "", token)

    def paired(self, request, code):
        return self.db.execute("""SELECT s.* FROM speaker_devices d JOIN plan_speakers s USING(code)
            JOIN booths b ON s.booth=b.id WHERE d.device=? AND d.code=? AND b.enabled=1""",
            (self.device(request), code)).fetchone()

    def deck_pair(self, device, code):
        return self.db.execute("""SELECT d.*,r.booth,r.source,b.name,s.rowid AS snapshot FROM presentation_devices d
            JOIN canva_remotes r USING(code) JOIN booths b ON b.id=r.booth
            LEFT JOIN plan_snapshots s ON s.booth=r.booth
            WHERE d.device=? AND d.code=? AND b.enabled=1""", (device,code)).fetchone()

    def deck_ids(self, booth, code):
        return {r[0] for r in self.db.execute(
            "SELECT presentation FROM remote_presentations WHERE booth=? AND code=?", (booth,code))}

    @staticmethod
    def deck_cards(snapshot, ids, source):
        candidates = []
        for doc in snapshot.get("rundowns", []):
            if doc.get("archived"):
                continue
            for segment in doc.get("segments", []):
                for card in segment.get("items", []):
                    pid = card.get("presentation", {}).get("presentationId")
                    if not isinstance(pid, str) or not pid or card.get("level") in (1, "ITEM_LEVEL_TEMPLATE"):
                        continue
                    if pid not in ids and hashlib.sha256(("presentation:"+pid).encode()).hexdigest() != source:
                        continue
                    if card_category(snapshot, card) == "PPT":
                        candidates.append((doc["id"],card["id"]))
        return candidates

    def deck_event(self, device, deck, snapshot, saved=None):
        # Unbound and reused presentation codes can follow a show but cannot
        # choose a destination for materials based on which show is live.
        booth, code = deck["booth"], deck["code"]
        live = self.live(booth)
        candidates = self.deck_cards(snapshot, self.deck_ids(booth, code), deck["source"])
        prior = (saved["document"],saved["item"]) if saved else ("","")
        active = [pair for pair in candidates if pair[0] == live]
        if prior[0] and prior not in candidates:
            if not snapshot:
                raise web.HTTPServiceUnavailable()
            with self.db:
                self.db.execute("DELETE FROM presentation_devices WHERE device=? AND code=?", (device,code))
            return None
        match = active[0] if active else prior if prior[0] else candidates[0] if len(candidates)==1 else ("","")
        if not saved or match != prior:
            with self.db:
                self.db.execute("INSERT OR REPLACE INTO presentation_devices(device,code,document,item) VALUES (?,?,?,?)",
                                (device,code,*match))
            saved = self.deck_pair(device,code)
        if match[0]:
            result = self.event(saved,snapshot)
            if result:
                result["presentation"] = True
            return result
        return dict(code=code, presentation=True, name="Remote · "+code.upper(), booth=deck["name"][:120],
                    date="", start=None, segments=[], locked=False, finished=False)

    def deck_waiting(self, device, code):
        # Snapshots are replaced, never edited in place. Recheck the card on
        # replacement, a new run or a new binding, without parsing the entire
        # library for every progress tick on every connected phone.
        previous = None
        while row := self.deck_pair(device, code):
            booth = row["booth"]
            live = self.live(booth)
            key = row["snapshot"], live, self.deck_ids(booth, code)
            if previous != key:
                event = self.deck_event(device, row, self.plan.library.cached(booth), row)
                if not event:
                    return
                row = self.deck_pair(device, code)
                previous = key
            # Only a speaker invitation grants access to material endpoints.
            result = {"locked":True, "presentation":True, "segments":event["segments"]}
            if live and live == row["document"]:
                result.update(self.standby(row))
            yield result
        # Keep the paired socket through a late booth binding, including End Live.
        while self.db.execute("SELECT 1 FROM speaker_devices WHERE device=? AND code=?", (device, code)).fetchone():
            yield self.waiting(code)

    def event(self, row, snapshot):
        doc, _ = self.presentation(snapshot, row["document"], row["item"])
        if not doc:
            return None
        groups = self.outline(snapshot, doc)
        segments = self.segments(groups, row["item"], set())
        locked = self.locked(row)
        ready = self.standby(row).get("getReady") if locked else None
        return {"code":row["code"], "name":doc.get("name","")[:160], "date":doc.get("date",""),
                "start":doc.get("startMinute"), "booth":row["name"][:120], "locked":locked,
                **({"getReady":ready} if ready is not None else {}),
                "finished":bool(row["finished"]), "segments":segments}

    def event_list(self, device):
        result = self.demo.events(device) if self.demo else []
        snapshots = {}
        for row in self.db.execute("""SELECT s.*, b.name, c.finished FROM speaker_devices d
            JOIN plan_speakers s USING(code) JOIN speaker_codes c USING(code)
            JOIN booths b ON b.id=s.booth WHERE d.device=? AND b.enabled=1""", (device,)):
            booth = row["booth"]
            if booth not in snapshots:
                record = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
                if not record:
                    raise web.HTTPServiceUnavailable()
                snapshots[booth] = json.loads(record[0])
            event = self.event(row, snapshots[booth])
            if event:
                result.append(event)
        decks = self.db.execute("SELECT code FROM presentation_devices WHERE device=?", (device,)).fetchall()
        for code, in decks:
            row = self.deck_pair(device, code)
            if row:
                if row["booth"] not in snapshots:
                    snapshots[row["booth"]] = self.plan.library.cached(row["booth"])
                event = self.deck_event(device,row,snapshots[row["booth"]],row)
                if event:
                    result.append(event)
        response = reply(result)
        response.etag = hashlib.sha256(response.body).hexdigest()
        return response, tuple(snapshots) if result else ()

    async def events(self, request):
        if request.host.lower() != urlsplit(self.gateway.origin).netloc.lower():
            raise web.HTTPNotFound()
        device = self.device(request)
        response, booths = self.event_list(device)
        tag = request.headers.get("If-None-Match")
        if not booths or tag != response.headers["ETag"] or self.gateway.stopping:
            return response
        # Only wait on booths already paired to this device. Register before
        # yielding so a Live change between two requests can never be missed.
        changed = asyncio.Event()
        for booth in booths:
            self.home_watchers.setdefault(booth, set()).add(changed)
        try:
            await asyncio.wait_for(changed.wait(), self.HOME_WAIT)
            response, _ = self.event_list(device)
            if tag != response.headers["ETag"]:
                return response
        except TimeoutError:
            pass
        finally:
            for booth in booths:
                listeners = self.home_watchers[booth]
                listeners.discard(changed)
                if not listeners:
                    self.home_watchers.pop(booth)
        return web.Response(status=304, headers={**NO_STORE, "ETag":tag})

    async def pair(self, request):
        if request.host.lower() != urlsplit(self.gateway.origin).netloc.lower():
            raise web.HTTPNotFound()
        self.gateway.check_origin(request)
        code, device = request.match_info["code"], self.device(request)
        demo = self.demo and code in self.demo.codes
        if request.method == "DELETE":
            if demo:
                await self.demo.remove((device, code))
                return reply({"removed":True})
            with self.db:
                self.db.execute("DELETE FROM speaker_devices WHERE device=? AND code=?", (device, code))
                self.db.execute("DELETE FROM presentation_devices WHERE device=? AND code=?", (device, code))
                self.push.forget(device)
            for ws in list(self.connections.get((device, code), ())):
                await ws.close(code=1008)
            return reply({"removed":True})
        token = request.cookies.get("mp_remote")
        if not device:
            token = secrets.token_urlsafe(32)
            device = self.gateway.digest("speaker-device", "", token)
        deck = self.gateway.remote.presentation_code(code)
        paired = self.deck_pair(device,code) if deck else self.paired(request, code)
        if not paired:
            address = self.gateway.client(request)[1]
            self.gateway.spend("speaker-pair:"+address, 30, 60)
            failures = "speaker-code-failures:"+address
            self.gateway.spend(failures, 8, 600)
        row = self.db.execute("""SELECT s.*, b.name, c.finished, c.expires FROM plan_speakers s
            JOIN speaker_codes c USING(code) JOIN booths b ON b.id=s.booth WHERE s.code=? AND b.enabled=1""",
            (code,)).fetchone()
        if demo:
            event = self.demo.join(device, code)
        elif deck:
            event = self.deck_event(device,deck,self.plan.library.cached(deck["booth"]),paired)
        elif not row and self.gateway.remote.temporary(code):
            event = {"kind":"slides", "code":code}
        elif not row or (not paired and row["expires"] <= int(time.time())):
            raise web.HTTPNotFound()
        else:
            event = self.event(row, self.plan.library.cached(row["booth"]))
        if not event:
            raise web.HTTPNotFound()
        if not paired:
            with self.db:
                if row:
                    self.db.execute("INSERT INTO speaker_devices VALUES (?,?)", (device, code))
                # Speakers may share the venue Wi-Fi. Only failed codes use the longer quota.
                self.db.execute("UPDATE limits SET hits=hits-1 WHERE scope=?", (failures,))
        response = reply(event)
        if "Authorization" not in request.headers:
            response.set_cookie("mp_remote", token, path="/remote/", httponly=True, samesite="Strict",
                                secure=self.gateway.origin.startswith("https:"), max_age=400*86400)
        return response

    def session(self, request):
        code = request.match_info["code"]
        if request.host.lower() != urlsplit(self.gateway.origin).netloc.lower():
            raise web.HTTPNotFound()
        if request.method != "GET":
            self.gateway.check_origin(request)
        row = self.paired(request, code)
        if not row:
            raise web.HTTPNotFound()
        return row

    def identity(self, request):
        row = self.session(request)
        keys = row["booth"], row["document"], row["item"]
        self.card(keys)
        if self.locked(row):
            raise web.HTTPConflict(text="This service is live.")
        return "speaker:" + row["code"], {"online":keys[0] in self.gateway.controls}, keys

    def parts(self, code):
        return self.db.execute("""SELECT p.*,a.* FROM plan_upload_parts p JOIN plan_assets a
            ON a.blob=p.version WHERE code=? ORDER BY p.slot""", (code,)).fetchall()

    def discard(self, code):
        self.db.execute("DELETE FROM plan_assets WHERE blob IN (SELECT version FROM plan_upload_parts WHERE code=?)", (code,))

    def capacity(self, request, limit):
        code = request.match_info["code"]
        # Reserve one additional set only. The existing one remains playable until the last check.
        return limit + sum(f["after_page"] is None for f in self.files(code)) + (
            len(self.parts(code)) if not request["batch"][1] else 0)

    def upload_scope(self, request, *, create=False):
        # A short invitation code can be reissued. Bind any cached draft to
        # this pairing and deck, even after reconnecting or restarting.
        code = request.match_info["code"]
        device = self.device(request)
        pair = device, code
        row = self.db.execute("SELECT nonce FROM speaker_upload_scopes WHERE device=? AND code=?", pair).fetchone()
        if row:
            nonce = row[0]
        elif create:
            nonce = secrets.token_hex(16)
            with self.db:
                self.db.execute("INSERT INTO speaker_upload_scopes VALUES (?,?,?)", (*pair, nonce))
        else:
            return None
        return self.gateway.digest("speaker-upload", nonce, self.source(code)[0] or "")

    def check_batch(self, request, digest):
        code = request.match_info["code"]
        batch, index, count = request["batch"]
        parts = self.parts(code)
        if "X-Slide-Scope" in request.headers:
            before = f'{parts[0]["batch"]}:{len(parts)}' if parts else ""
            if (request.headers["X-Slide-Scope"] != self.upload_scope(request) or
                    (not index and request.headers.get("X-Slide-Before", "") != before)):
                raise web.HTTPConflict(text="The upload changed. Reload the page.")
        if index and (len(parts) != index or parts[0]["batch"] != batch or parts[0]["total"] != count):
            raise web.HTTPConflict(text="Resume from the first missing file.")
        if request.get("base") != self.source(code)[0] or request.get("digest", digest) != digest:
            raise web.HTTPConflict(text="Select the current files again.")

    def source(self, code):
        guest = self.db.execute("SELECT canva FROM plan_speakers WHERE code=?", (code,)).fetchone()
        if guest and guest[0]:
            return guest[0], [guest[0]]
        files = [f for f in self.files(code) if f["after_page"] is None]
        return deck_id(files), [f["blob"] for f in files]

    def fingerprints(self, versions):
        keys = []
        for v in versions:
            check = self.plan.rehearsal.report(v, internal=True)
            if check["state"] != "ok" or not check.get("keys") or len(check["keys"]) != check["pages"]:
                return []
            keys.extend(check["keys"])
        return keys

    def old_pages(self, code, deck):
        row = self.db.execute("SELECT pages FROM plan_slide_sources WHERE code=? AND deck=?", (code, deck)).fetchone()
        return json.loads(row[0]) if row else []

    def schedule(self, code, previous, latest):
        if previous and latest != previous:
            # If the booth is offline it may still have the first of several revisions.
            self.db.execute("""INSERT INTO plan_revisions VALUES (?,?,?)
                ON CONFLICT(code) DO UPDATE SET target=excluded.target""", (code, previous, latest))

    def replacing(self, old, new):
        """Preserve the speaker's ordering when the PIC replaces an attachment in place."""
        link = self.db.execute("SELECT * FROM plan_speaker_files WHERE asset=? AND version=?",
                               (old["id"], old["blob"])).fetchone()
        if not link:
            return
        code = link["code"]
        if old["mime"].split("/")[0] != new["mime"].split("/")[0]:
            raise web.HTTPConflict(text="Use the same type of material for this speaker file.")
        # The booth editor only changes objects on existing slides. The same
        # deck is already placed. Re-matching by changed pixels would lose clips.
        if link["after_page"] is None and not new.get("deck"):
            previous, versions = self.source(code)
            keys = json.dumps(self.fingerprints(versions))
            self.db.execute("INSERT OR REPLACE INTO plan_slide_sources VALUES (?,?,?)", (code, previous, keys))
            self.db.execute("INSERT OR IGNORE INTO plan_anchor_updates VALUES (?,?)", (code, keys))
            latest = deck_id([new if f["id"] == old["id"] else f for f in self.files(code)
                              if f["after_page"] is None])
            self.schedule(code, previous, latest)
        self.db.execute("UPDATE plan_speaker_files SET version=? WHERE asset=?", (new["blob"], old["id"]))

    def move_suggestions(self, code, old_pages, pages):
        pending = self.db.execute("SELECT pages FROM plan_anchor_updates WHERE code=?", (code,)).fetchone()
        if pending:
            old_pages = json.loads(pending[0])
            self.db.execute("DELETE FROM plan_anchor_updates WHERE code=?", (code,))
        matches = match_pages(old_pages, pages)
        for f in self.files(code):
            if f["after_page"] is not None:
                self.db.execute("UPDATE plan_speaker_files SET after_page=? WHERE code=? AND asset=?",
                                (matches.get(f["after_page"], 0), code, f["id"]))

    def promote(self, row, parts, canva=""):
        code = row["code"]
        previous, versions = self.source(code)
        old_pages = self.fingerprints(versions)
        pages = self.fingerprints([canva] if canva else [p["blob"] for p in parts])
        current = self.files(code)
        with self.db:
            self.move_suggestions(code, old_pages, pages)
            self.plan.rehearsal.compare(versions, [canva] if canva else [p["blob"] for p in parts])
            if previous:
                self.db.execute("INSERT OR REPLACE INTO plan_slide_sources VALUES (?,?,?)",
                                (code, previous, json.dumps(old_pages)))
            for f in current:
                if f["after_page"] is not None:
                    continue
                self.db.execute("INSERT OR IGNORE INTO plan_asset_removals VALUES (?,?,?,?)",
                                (f["id"], row["booth"], row["document"], row["item"]))
                self.db.execute("DELETE FROM plan_asset_receipts WHERE id=?", (f["id"],))
                self.db.execute("DELETE FROM plan_assets WHERE id=? AND blob=?", (f["id"], f["blob"]))
            self.db.execute("UPDATE plan_speakers SET canva=? WHERE code=?", (canva, code))
            self.db.executemany("INSERT INTO plan_speaker_files VALUES (?,?,?,NULL)",
                                [(code, p["id"], p["blob"]) for p in parts])
            self.db.execute("DELETE FROM plan_upload_parts WHERE code=?", (code,))
            latest = self.source(code)[0]
            self.schedule(code, previous, latest)
        for v in versions:
            if not v.startswith("canva-"):
                self.plan.rehearsal.purge(v)

    def finish_replacement(self, code):
        pages = self.fingerprints(self.source(code)[1])
        if pages:
            with self.db:
                self.move_suggestions(code, [], pages)

    def resume(self, code):
        parts = self.parts(code)
        if parts and len(parts) == parts[0]["total"]:
            self.settle(parts[0]["version"])

    def settle(self, version):
        pending = self.db.execute("""SELECT code FROM plan_anchor_updates JOIN plan_speaker_files USING(code)
            WHERE version=? AND after_page IS NULL""", (version,)).fetchone()
        if pending:
            self.finish_replacement(pending[0])
        row = self.db.execute("""SELECT s.* FROM plan_speakers s JOIN plan_upload_parts p ON s.code=p.code
            WHERE p.version=?""", (version,)).fetchone()
        if not row or self.locked(row):
            return
        parts = self.parts(row["code"])
        if len(parts) != parts[0]["total"] or any(self.plan.rehearsal.report(p["blob"])["state"]
                                                  not in ("ok", "booth") for p in parts):
            return
        try:
            self.card((row["booth"], row["document"], row["item"]))
        except web.HTTPConflict:
            return
        self.promote(row, parts)

    def record(self, request, row):
        code = request.match_info["code"]
        if "batch" in request:
            batch, index, count = request["batch"]
            if not index:
                self.discard(code)
            self.db.execute("INSERT INTO plan_upload_parts VALUES (?,?,?,?,?)",
                            (code, batch, index, count, row["blob"]))
            return
        if "after_page" in request and self.source(code)[0] != request["base"]:
            raise web.HTTPConflict(text="Select a slide in the current presentation.")
        if not row["mime"].startswith("video/"):
            self.db.execute("UPDATE plan_speakers SET canva='' WHERE code=?", (code,))
            if row["mime"].startswith("application/") or request.headers.get("X-Slide-Set") == "new":
                # Only the latest set belongs in practice. Retain the PIC's attachments.
                self.db.execute("DELETE FROM plan_speaker_files WHERE code=? AND after_page IS NULL", (code,))
        self.db.execute("INSERT OR REPLACE INTO plan_speaker_files VALUES (?,?,?,?)",
                        (request.match_info["code"], row["id"], row["blob"], request.get("after_page")))

    def files(self, code):
        return self.db.execute("""SELECT a.id,a.blob,a.name,a.mime,s.after_page,r.confirmed,c.reference,e.deck
            FROM plan_speaker_files s JOIN plan_assets a ON a.id=s.asset AND a.blob=s.version
            LEFT JOIN plan_asset_edits e ON e.blob=a.blob AND e.booth=a.booth AND e.asset=a.id
            LEFT JOIN plan_asset_receipts r ON r.id=s.asset AND r.version=s.version
            LEFT JOIN plan_clip_choices c ON c.version=s.version
            WHERE s.code=? ORDER BY s.rowid""", (code,)).fetchall()

    def acknowledge(self, booth, doc):
        cached = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
        if cached:
            snapshot = json.loads(cached[0])
            for index, prior in enumerate(snapshot.get("rundowns", [])):
                if prior["id"] == doc["id"] and int(prior.get("revision", 0)) < int(doc["revision"]):
                    snapshot["rundowns"][index] = doc
                    with self.db:
                        self.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?", (json.dumps(snapshot),booth))
        self.gateway.plans_changed(booth)

    async def sync(self, row):
        from plan_materials import replace_slides
        code, booth = row["code"], row["booth"]
        try:
            await replace_slides(self.plan, booth, ("myPlan", "", ""), {
                "doc":row["document"], "item":row["item"], "previous":row["previous"], "target":row["target"]
            }, automatic=True)
        except (web.HTTPServiceUnavailable, web.HTTPTooManyRequests, ConnectionError, TimeoutError):
            return
        except web.HTTPException:
            # A stale revision, ambiguous position or rejected edit needs a PIC decision.
            pass
        with self.db:
            self.db.execute("DELETE FROM plan_revisions WHERE code=? AND target=?", (code, row["target"]))
        self.gateway.plans_changed(booth)

    async def dispatch(self, online):
        for booth in online & self.gateway.plan_file_booths:
            if (target := self.gateway.controls.get(booth)) and not target.closed:
                await self.plan.assets.kick(booth, target)
        for row in self.db.execute("""SELECT s.*,r.previous,r.target FROM plan_revisions r
            JOIN plan_speakers s ON r.code=s.code""").fetchall():
            booth = row["booth"]
            if (booth not in online or booth in self.updates or self.locked(row)
                    or self.db.execute("SELECT 1 FROM plan_anchor_updates WHERE code=?", (row["code"],)).fetchone()
                    or "planMaterials" not in self.gateway.plan_features.get(booth, ())
                    or any(f["after_page"] is None and (f["confirmed"] or 0) <= 0 for f in self.files(row["code"]))):
                continue
            task = self.updates[booth] = asyncio.create_task(self.sync(row))
            task.add_done_callback(lambda _, key=booth: self.updates.pop(key, None))

    def sequence(self, row, result):
        from plan_materials import occurrence
        code, booth = row["code"], row["booth"]
        cached = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
        if not cached:
            return
        target = self.source(code)[0]
        result["target"] = target
        for doc in json.loads(cached[0]).get("rundowns", []):
            if doc["id"] != row["document"]:
                continue
            for seg in doc.get("segments", []):
                for at, card in enumerate(seg.get("items", [])):
                    if card["id"] != row["item"]:
                        continue
                    result["timer"] = seg.get("media", {}).get("stageTimerSeconds")
                    pid = card.get("presentation", {}).get("presentationId")
                    result["assigned"] = bool(pid and (not target or pid == target))
                    if not pid or not target or pid != target:
                        return
                    try:
                        _, cards, _, _ = occurrence(seg, at)
                    except web.HTTPException:
                        result["assigned"] = False
                        return
                    self.running_order(result, cards, pid)
                    return

    def running_order(self, result, cards, pid):
        # Preserve booth ranges, custom order and individual builds. Do not send paths to the phone.
        canva = result.get("canva")
        files = [dict(canva, version=canva["id"])] if canva else result["files"]
        lookup = {}
        for f in files:
            check = f["check"]
            for num in range(1, check.get("pages",0)+1):
                builds = check["builds"][num-1] if check.get("builds") else [False]
                for step, movie in enumerate(builds, 1):
                    if f.get("name","").lower().endswith(".pptx"):
                        ident = f"{pid}-s{num}" + (f"-b{step-1}" if step > 1 else "")
                    else:
                        ident = f"{pid}-s{len(lookup)+1}"
                    lookup[ident] = None if num in check.get("hidden", []) else {
                        "version":f["version"],"n":num,"step":step,"movie":movie}
        videos = {f.pop("placedId"):f for f in result["files"] if "placedId" in f}
        order = []
        for c in cards:
            if "media" in c:
                video = videos.get(c["id"])
                entry = {"video":True,"card":c["id"],"name":c["media"].get("name") or "Video"}
                if video:
                    video["placed"] = True
                    entry.update(version=video["version"], seconds=video["check"].get("seconds"))
                order.append(entry)
                continue
            bounds = c["presentation"].get("slideRange", {})
            # Match the booth's playing_range. New slides follow the saved
            # order in source order, before the inclusive bounds are applied.
            ids = list(lookup)
            if order_ids := bounds.get("slideOrder"):
                rank = {key: i for i, key in enumerate(order_ids)}
                ids.sort(key=lambda key: rank.get(key, len(order_ids)))
            if not ids:
                continue
            try:
                start = ids.index(bounds.get("firstSlideId",ids[0]))
                end = ids.index(bounds.get("lastSlideId",ids[-1]))
                if end < start:
                    raise ValueError()
                order.extend(lookup[key] | {"card":c["id"]} for key in ids[start:end+1] if lookup[key])
            except (KeyError, ValueError):
                result["orderPending"] = True
                return
        result["order"] = order

    def summary(self, row):
        files = [{"name":f["name"], "kind":f["mime"].split("/")[0], "version":f["blob"],
                  "after":f["after_page"], "arrived":(f["confirmed"] or 0)>0,
                  "check":self.plan.rehearsal.report(f["blob"]),
                  **({"placedId":f'myplan-{f["id"]}-{f["blob"]}', "reference":bool(f["reference"])}
                     if f["after_page"] is not None else {})} for f in self.files(row["code"])]
        package = self.db.execute("SELECT id,name FROM plan_canva WHERE id=? AND booth=?",
                                  (row["canva"], row["booth"])).fetchone()
        result = {"code":row["code"], "minutes":row["minutes"], "files":files, "locked":self.locked(row)}
        if parts := self.parts(row["code"]):
            states = [self.plan.rehearsal.report(p["blob"])["state"] for p in parts]
            result["upload"] = {"batch":parts[0]["batch"], "total":parts[0]["total"],
                                "received":[p["digest"] for p in parts],
                                "checked":states.count("ok"),
                                "failed":"error" in states}
        if package:
            result["canva"] = dict(package) | {"check":self.plan.rehearsal.report(package["id"])}
        self.sequence(row, result)
        for f in files:
            f.pop("placedId", None)
        return result

    def for_pic(self, booth):
        return [self.summary(row) | {"document":row["document"], "item":row["item"]}
                for row in self.db.execute("SELECT * FROM plan_speakers WHERE booth=?", (booth,))]

    async def status(self, request):
        if self.demo and request.match_info["code"] in self.demo.codes:
            return await self.demo.material(request, "status")
        row = self.session(request)
        code = row["code"]
        self.gateway.spend("speaker-read:"+code, 120, 60)
        self.card((row["booth"], row["document"], row["item"]))
        result = self.summary(row)
        if not result["locked"]:
            result["uploadScope"] = self.upload_scope(request, create=True)
        for entry in result.get("order", []):
            entry.pop("card", None)

        result["driveAvailable"] = self.plan.assets.drive.enabled
        result["canvaAvailable"] = self.plan.canva.available(row["booth"], row["booth"] in self.gateway.controls)
        if job := self.jobs.get(code):
            result["preparing"] = job["progress"]
            if job["task"].done():
                result["problem"] = job["task"].result()
                self.jobs.pop(code, None)
                del result["preparing"]
        return reply(result)

    async def picture(self, request):
        if self.demo and request.match_info["code"] in self.demo.codes:
            return await self.demo.material(request, "picture")
        row = self.session(request)
        self.card((row["booth"], row["document"], row["item"]))
        version = request.match_info["version"]
        if version != row["canva"] and not any(f["blob"] == version for f in self.files(row["code"])):
            raise web.HTTPNotFound()
        page = int(request.match_info["page"])
        check = self.plan.rehearsal.report(version)
        if page == 0 and check.get("state") == "ok" and any(
                f["blob"] == version and f["mime"] == "video/mp4" for f in self.files(row["code"])):
            return web.FileResponse(self.plan.assets.root / version, headers=NO_STORE | {"Content-Type":"video/mp4"})
        if step := request.query.get("step"):
            if (not re.fullmatch("[1-9][0-9]?", step) or check.get("state") != "ok"
                    or not 1 <= page <= len(check.get("builds", [])) or int(step) > len(check["builds"][page-1])):
                raise web.HTTPNotFound()
            movie = request.query.get("movie") == "1"
            file = self.plan.rehearsal.root / version / (f"{page}-{step}" + (".mp4" if movie else ".jpg"))
            if not file.is_file():
                raise web.HTTPNotFound()
            return web.FileResponse(file, headers=NO_STORE | {"Content-Type":"video/mp4" if movie else "image/jpeg"})
        if path := self.plan.rehearsal.picture(version, page):
            return web.FileResponse(path, headers=NO_STORE | {"Content-Type":"image/jpeg"})
        raise web.HTTPNotFound()

    async def preview(self, request):
        account = self.plan.account(self.plan.identity(request))
        booth, version = request.match_info["id"], request.match_info["version"]
        self.plan.paired(booth, account)
        if self.db.execute("""SELECT 1 FROM plan_rehearsal WHERE booth=? AND version=?""", (booth,version)).fetchone():
            if path := self.plan.rehearsal.picture(version, int(request.match_info["page"])):
                step = request.query.get("step")
                if step and re.fullmatch(r"[1-9][0-9]{0,2}", step):
                    build = path.with_name(f"{path.stem}-{step}.jpg")
                    if build.is_file():
                        path = build
                    elif step != "1":
                        raise web.HTTPNotFound()
                return web.FileResponse(path, headers=NO_STORE | {"Content-Type":"image/jpeg"})
        raise web.HTTPNotFound()

    async def prepare(self, row, link, progress):
        code = row["code"]
        try:
            result = await self.plan.canva.prepare(row["booth"], link, progress)
            if "presentation" not in result:
                return result.get("error") or "Check the Canva link."
            if self.locked(row):
                return ""
            target = result["presentation"]["id"]
            while self.plan.rehearsal.report(target)["state"] == "checking":
                await asyncio.sleep(.25)
            if self.locked(row) or not self.waiting(code):
                return ""
            if self.plan.rehearsal.report(target)["state"] == "error":
                return "Check the public view link."
            with self.db:
                self.discard(code)
            self.promote(row, [], target)
            self.gateway.plans_changed(row["booth"])
            return ""
        except (web.HTTPException, OSError, ValueError):
            return "Check the public view link."

    async def receive(self, request):
        if self.demo and request.match_info["code"] in self.demo.codes:
            return await self.demo.material(request, "receive")
        code = request.match_info["code"]
        _, _, keys = self.identity(request)
        row = self.session(request)
        self.gateway.spend("speaker-in:"+code, 64, 3600)
        remote = None
        if request.match_info["action"] == "options":
            data = await object_body(request)
            if "discard" in data:
                self.identity(request)
                parts = self.parts(code)
                if not parts or data["discard"] != parts[0]["batch"] or data.get("count") != len(parts):
                    raise web.HTTPConflict(text="The upload changed. Reload the page.")
                with self.db:
                    self.discard(code)
                    self.db.execute("DELETE FROM speaker_upload_scopes WHERE code=?", (code,))
                for part in parts:
                    self.plan.rehearsal.purge(part["blob"])
                self.gateway.plans_changed(keys[0])
                return reply({"discarded":True})
            minutes = data.get("minutes")
            if minutes is not None and not (type(minutes) is int and 1 <= minutes <= 240):
                raise web.HTTPBadRequest()
            self.identity(request)
            with self.db:
                self.db.execute("UPDATE plan_speakers SET minutes=? WHERE code=?", (minutes,code))
            self.gateway.plans_changed(keys[0])
            return reply({"minutes":minutes})
        if code in self.jobs and not self.jobs[code]["task"].done():
            raise web.HTTPConflict(text="Already preparing the slides.")
        if request.match_info["action"] == "link":
            link = (await object_body(request)).get("link")
            if not isinstance(link, str):
                raise web.HTTPBadRequest()
            if re.match(r"https://(?:www\.canva\.com|canva\.link)/", link):
                public_canva_link(link)
                if not self.plan.canva.available(keys[0], keys[0] in self.gateway.controls):
                    raise web.HTTPServiceUnavailable(text="Canva is unavailable. Send a PDF instead.")
                self.gateway.spend("speaker-canva:"+keys[0], 12, 600)
                progress = {}
                self.jobs[code] = {"progress":progress,"task":asyncio.create_task(self.prepare(row,link,progress))}
                return reply({"preparing":True},202)
            remote = await self.plan.assets.drive.resolve({"link":link,"kind":"deck"})
        ext = remote.ext if remote else upload_name(request)[1]
        if ext == ".mp4":
            after = request.headers.get("X-After-Slide", "")
            if not re.fullmatch("[1-9][0-9]{0,2}", after):
                raise web.HTTPBadRequest(text="Choose the preceding slide.")
            if self.db.execute("SELECT 1 FROM plan_anchor_updates WHERE code=?", (code,)).fetchone():
                raise web.HTTPConflict(text="Check the new slides first.")
            request["base"], versions = self.source(code)
            if int(after) > sum(self.plan.rehearsal.report(v).get("pages", 0) for v in versions):
                raise web.HTTPConflict(text="Select a slide in the current presentation.")
            request["after_page"] = int(after)
        elif request.headers.get("X-Slide-Batch") or ext in (".pptx", ".pdf") or remote:
            batch = request.headers.get("X-Slide-Batch", secrets.token_hex(16))
            slot = request.headers.get("X-Slide-Index", "0")
            count = request.headers.get("X-Slide-Count", "1")
            if (not re.fullmatch("[0-9a-f]{32,64}", batch) or not re.fullmatch("[0-9]{1,2}", slot)
                    or not re.fullmatch("[1-9][0-9]?", count) or not int(slot) < int(count) <= MAX_IMAGE_SLIDES
                    or int(count) != 1 and ext not in (".jpg", ".jpeg", ".png", ".webp")):
                raise web.HTTPBadRequest()
            request["batch"] = (batch, int(slot), int(count))
            request["base"] = self.source(code)[0]
            if "X-Slide-Digest" in request.headers:
                request["digest"] = request.headers["X-Slide-Digest"]
        if request.match_info.get("version"):
            prior = next((f for f in self.files(code) if f["blob"] == request.match_info["version"]), None)
            if not prior or prior["mime"].split("/")[0] != "application" or ext not in (".pdf", ".pptx"):
                raise web.HTTPConflict()
            if request.headers.get("If-Match") != '"' + prior["blob"] + '"':
                raise web.HTTPConflict()
        response = await self.plan.assets.save_upload(request,self.identity,"speaker",remote=remote)
        if code in self.jobs and self.jobs[code]["task"].done():
            self.jobs.pop(code)
        return reply({"sent":True},response.status)

    async def stop(self, _):
        await self.push.stop()
        for listeners in self.home_watchers.values():
            for watcher in listeners:
                watcher.set()
        for timer in self.release_timers.values():
            timer.cancel()
        self.release_timers.clear()
        updates = list(self.updates.values())
        for task in updates:
            task.cancel()
        await asyncio.gather(*updates, return_exceptions=True)
        for job in self.jobs.values():
            job["task"].cancel()
        await asyncio.gather(*(j["task"] for j in self.jobs.values()), return_exceptions=True)

    def routes(self, app):
        from remote_demo import Demos
        self.demo = Demos(self)
        app.cleanup_ctx.append(self.demo.context)
        app.router.add_get("/plan/api/booths/{id}/slides/{version:[a-z0-9-]{32,39}}/{page:[0-9]{1,3}}",
                           self.preview, allow_head=False)
        prefix = "/plan/api/booths/{id}/documents/{doc}/items/{item}/speaker"
        app.router.add_post(prefix,self.invite)
        app.router.add_delete(prefix,self.invite)
        app.router.add_patch(prefix,self.invite)
        prefix = "/remote/speaker/{code:[a-z][0-9]{3}}"
        app.router.add_get("/remote/speaker/events",self.events,allow_head=False)
        app.router.add_post("/remote/speaker/push",self.push.register)
        app.router.add_post(prefix+"/device",self.pair)
        app.router.add_delete(prefix+"/device",self.pair)
        app.router.add_get(prefix,self.status,allow_head=False)
        app.router.add_get(prefix+"/{version:[a-z0-9-]{32,39}}/{page:[0-9]{1,3}}",self.picture,allow_head=False)
        app.router.add_post(prefix+"/{action:link|file|options}",self.receive)
        app.router.add_post(prefix+"/{action:link|file}/{version:[0-9a-f]{32}}",self.receive)
        app.on_startup.append(self.restore_locks)
        app.on_shutdown.append(self.stop)
