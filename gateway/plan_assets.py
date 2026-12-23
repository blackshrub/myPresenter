"""Authenticated file handoff for saved myPlan cards."""

import asyncio
import hashlib
import hmac
import json
import os
import re
import secrets
import time
import unicodedata
import zipfile
from contextlib import suppress
from pathlib import Path
from urllib.parse import quote, unquote

from aiohttp import web
from aiohttp.helpers import content_disposition_header
from access import object_body
from plan_safety import screen_text
from plan_push import PlanPush
from plan_drive import Drive, File as DriveFile

MIB = 1024 * 1024
MAX_BOOTH = 4096 * MIB
MAX_STORE = 16384 * MIB
MAX_CARD = 8
MAX_IMAGE_SLIDES = 24
MAX_FILES = 4096
TRANSFER_SECONDS = 930
BLOCK = 256 * 1024
SCAN_TIMEOUT_SECONDS = 90
ASSET_ID = re.compile(r"[0-9a-f]{32}\Z")
LIMITS = {
    ".pdf": ("application/pdf", 64 * MIB),
    ".pptx": ("application/vnd.openxmlformats-officedocument.presentationml.presentation", 64 * MIB),
    ".png": ("image/png", 24 * MIB),
    ".jpg": ("image/jpeg", 24 * MIB),
    ".jpeg": ("image/jpeg", 24 * MIB),
    ".webp": ("image/webp", 24 * MIB),
    ".mp4": ("video/mp4", 512 * MIB),
}
NO_STORE = {"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"}


def card_category(snapshot, card):
    if category := card.get("libraryCategory"):
        return category
    if "media" in card:
        return "Media"
    if pid := card.get("presentation", {}).get("presentationId"):
        return next((p.get("library", "") for p in snapshot.get("presentations", []) if p["id"] == pid), "")
    return ""


def upload_name(request):
    try:
        name = unicodedata.normalize("NFC", unquote(request.headers.get("X-File-Name", ""), errors="strict"))
    except UnicodeError:
        raise web.HTTPBadRequest(text="Use a file name without special characters.") from None
    return checked_name(name)


def checked_name(name):
    if not name or len(name.encode()) > 200 or any(
        ch in '/\\:*?<>|"' or unicodedata.category(ch).startswith("C") for ch in name
    ):
        raise web.HTTPBadRequest(text="Use a file name without special characters.")
    screen_text(name)
    extension = Path(name).suffix.lower()
    if extension not in LIMITS:
        raise web.HTTPUnsupportedMediaType(text="Select a PDF, PPTX, PNG, JPG, WebP, or MP4 file.")
    return name, extension


def matches_file(header, extension):
    if extension == ".pdf":
        return header.startswith(b"%PDF-")
    if extension == ".pptx":
        return header.startswith(b"PK\x03\x04")
    if extension == ".png":
        return header.startswith(b"\x89PNG\r\n\x1a\n")
    if extension in (".jpg", ".jpeg"):
        return header.startswith(b"\xff\xd8\xff")
    if extension == ".webp":
        return header[:4] == b"RIFF" and header[8:12] == b"WEBP"
    return len(header) >= 16 and header[4:8] == b"ftyp" and int.from_bytes(header[:4], "big") >= 16


def presentation_package(path):
    """Verify the package type without extracting the archive or executing its content."""
    try:
        with zipfile.ZipFile(path) as deck:
            entries = deck.infolist()
            if len(entries) > 10000 or sum(item.file_size for item in entries) > 256 * MIB:
                return False
            names = {item.filename for item in entries}
            if len(names) != len(entries) or not {"[Content_Types].xml", "ppt/presentation.xml"} <= names:
                return False
            if any(item.flag_bits & 1 or item.filename.startswith(("/", "\\")) or "\\" in item.filename
                   or ".." in item.filename.split("/") or item.filename.lower().endswith("vbaproject.bin")
                   for item in entries):
                return False
            if not any(re.fullmatch(r"ppt/slides/slide[0-9]+\.xml", name) for name in names):
                return False
            if deck.getinfo("[Content_Types].xml").file_size > MIB:
                return False
            types = deck.read("[Content_Types].xml")
            return (b"presentationml.presentation.main+xml" in types and b"macroenabled" not in types.lower())
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile):
        return False


class LibraryFile:
    """A scanned Web upload for a booth's library. Moving it to the transfer uses it up."""

    def __init__(self, path, name, ext):
        self.path, self.name, self.ext = path, name, ext

    async def download(self, stage, maximum):
        try:
            os.replace(self.path, stage)
        except FileNotFoundError:
            raise web.HTTPNotFound() from None
        size = stage.stat().st_size
        if size > maximum:
            raise web.HTTPRequestEntityTooLarge(max_size=maximum, actual_size=size)

        def digest():
            with stage.open("rb") as file:
                return hashlib.file_digest(file, "sha256").hexdigest()
        return size, await asyncio.to_thread(digest)


class PlanAssets:
    def __init__(self, plan, *, asset_root=None):
        self.plan = plan
        self.gateway = plan.gateway
        self.db = plan.db
        database = self.db.execute("PRAGMA database_list").fetchone()["file"]
        self.store_limit = MAX_STORE
        root = asset_root or os.environ.get("MP_PLAN_ASSET_DIR")
        if not database and not root:
            raise ValueError("myPlan attachments need a durable storage directory")
        self.root = Path(root) if root else Path(database + ".attachments")
        self.root.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.scanner = os.environ.get("MP_PLAN_CLAMDSCAN", "")
        self.require_scan = plan.origin.startswith("https:")
        if self.scanner and (not Path(self.scanner).is_absolute() or not os.access(self.scanner, os.X_OK)):
            raise ValueError("MP_PLAN_CLAMDSCAN must be the absolute path to executable clamdscan")
        self.drive = Drive(self)
        self.active = set()
        # A picture or video from the Web for a booth's library: booth -> (blob, name, extension).
        self.library_media = {}
        self.inflight = {}
        self.db.execute("""
            CREATE TABLE IF NOT EXISTS plan_assets (
                id TEXT PRIMARY KEY, booth TEXT NOT NULL REFERENCES booths(id),
                document TEXT NOT NULL, item TEXT NOT NULL, blob TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL, mime TEXT NOT NULL, bytes INTEGER NOT NULL,
                digest TEXT NOT NULL, changed INTEGER NOT NULL
            )
        """)
        self.db.execute("CREATE INDEX IF NOT EXISTS plan_asset_card ON plan_assets(booth,document,item)")
        self.db.execute("""CREATE TABLE IF NOT EXISTS plan_asset_canva (
            blob TEXT PRIMARY KEY, origin TEXT NOT NULL)""")
        self.db.execute("""CREATE TRIGGER IF NOT EXISTS plan_canva_remove AFTER DELETE ON plan_assets
            BEGIN DELETE FROM plan_asset_canva WHERE blob=OLD.blob; END""")
        self.db.execute("""CREATE TRIGGER IF NOT EXISTS plan_canva_replace AFTER UPDATE OF blob ON plan_assets
            BEGIN DELETE FROM plan_asset_canva WHERE blob=OLD.blob; END""")
        self.db.execute("""
            CREATE TABLE IF NOT EXISTS plan_asset_receipts (
                id TEXT PRIMARY KEY REFERENCES plan_assets(id), version TEXT NOT NULL, confirmed INTEGER NOT NULL
            )
        """)
        self.db.execute("""
            CREATE TABLE IF NOT EXISTS plan_asset_removals (
                id TEXT PRIMARY KEY, booth TEXT NOT NULL REFERENCES booths(id),
                document TEXT NOT NULL, item TEXT NOT NULL
            )
        """)
        # A standalone poster/video keeps its card ID, even if a different
        # file is later chosen. Confirm its media path without storing a path.
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_media_sources (
                blob TEXT PRIMARY KEY, proof TEXT NOT NULL);
            CREATE TRIGGER IF NOT EXISTS plan_source_remove AFTER DELETE ON plan_assets
                BEGIN DELETE FROM plan_media_sources WHERE blob=OLD.blob; END;
            CREATE TRIGGER IF NOT EXISTS plan_source_replace AFTER UPDATE OF blob ON plan_assets
                WHEN OLD.blob != NEW.blob
                BEGIN DELETE FROM plan_media_sources WHERE blob=OLD.blob; END;
        """)
        # Keep the last binding even after a PIC replaces or removes the file.
        # A delayed booth autosave must never silently re-create that attachment.
        self.db.execute("""
            CREATE TABLE IF NOT EXISTS plan_asset_edits (
                booth TEXT NOT NULL, deck TEXT NOT NULL, asset TEXT NOT NULL, blob TEXT NOT NULL,
                PRIMARY KEY(booth,deck)
            )
        """)
        self.db.execute("CREATE UNIQUE INDEX IF NOT EXISTS plan_edited_version ON plan_asset_edits(blob)")
        self.db.commit()
        from plan_uploads import Uploads
        self.uploads = Uploads(self)
        self.last_cleanup = 0
        self.push = PlanPush(plan)

    def cleanup(self):
        now = int(time.time())
        if now - self.last_cleanup < 3600:
            return
        self.last_cleanup = now
        used = {row["blob"] for row in self.db.execute("SELECT blob FROM plan_assets")} | self.active
        used.update(row[0] for row in self.db.execute("SELECT blob FROM plan_originals WHERE blob IS NOT NULL"))
        for path in self.root.iterdir():
            blob = path.name.removesuffix(".part")
            if not ASSET_ID.fullmatch(blob) or blob in used:
                continue
            try:
                if path.stat().st_mtime < now - 3600:
                    path.unlink()
            except FileNotFoundError:
                pass

    def identity(self, request):
        account = self.plan.account(self.plan.identity(request))
        booth, document, item = (request.match_info[k] for k in ("id", "doc", "item"))
        device = self.plan.paired(booth, account)
        if not all(ident and len(ident) <= 96 for ident in (document, item)):
            raise web.HTTPNotFound()
        return account, device, (booth, document, item)

    def attachment(self, keys, ident):
        if not ASSET_ID.fullmatch(ident):
            raise web.HTTPNotFound()
        row = self.db.execute(
            """SELECT * FROM plan_assets a WHERE booth=? AND document=? AND item=? AND id=?
               AND NOT EXISTS (SELECT 1 FROM plan_upload_parts p WHERE p.version=a.blob)""", (*keys, ident)
        ).fetchone()
        if not row:
            raise web.HTTPNotFound()
        return row

    @staticmethod
    def metadata(row):
        result = {k: row[k] for k in ("id", "document", "item", "name", "mime", "bytes", "digest", "changed")}
        result["version"] = row["blob"]
        if "deck" in row.keys() and row["deck"]:
            result.update(edited=True, presentationId=row["deck"])
        return result

    def mark_usage(self, booth, files, snapshot, pending):
        """Match active sources by revision. Names and receipt order are ambiguous."""
        if not files:
            return
        docs = {doc["id"]: doc for collection in ("templates", "rundowns")
                for doc in snapshot.get(collection, [])}
        docs.update({edit["id"]: edit["draft"] for edit in pending if edit.get("draft")})
        sources = dict(self.db.execute("""
            SELECT s.blob,s.proof FROM plan_media_sources s
            JOIN plan_assets a ON a.blob=s.blob WHERE a.booth=?""", (booth,)))
        by_card = {}
        placed = {}
        for f in files:
            key = (f["document"], f["item"])
            by_card.setdefault(key, []).append(f)
            if f["mime"] == "video/mp4":
                placed[(f["document"], f'myplan-{f["id"]}-{f["version"]}')] = f
        for document, doc in docs.items():
            for group in doc.get("segments", []):
                for item in group.get("items", []):
                    key = (document, item["id"])
                    if key in placed and item.get("media"):
                        placed[key]["usedBy"] = item["id"]
                    attached = by_card.get(key)
                    if not attached:
                        continue
                    deck = (item.get("presentation") or {}).get("presentationId") or ""
                    path = (item.get("media") or {}).get("path")
                    if deck.startswith("images-"):
                        images = [dict(f, blob=f["version"]) for f in attached if f["mime"].startswith("image/")]
                        versions = {f["version"] for f in self.plan.rehearsal.image_order(booth, deck, images)}
                        for f in attached:
                            if f["version"] in versions:
                                f["usedBy"] = item["id"]
                    elif deck:
                        for f in attached:
                            if deck in (f.get("presentationId"), f'plan-deck-{f["id"]}-{f["version"]}'):
                                f["usedBy"] = item["id"]
                    elif path:
                        proof = self.plan.gateway.digest("plan-media", booth, path)
                        for f in attached:
                            if sources.get(f["version"]) == proof:
                                f["usedBy"] = item["id"]

    def shelf(self, booth):
        return [self.metadata(row) | (
            {"arrived": None, "downloadFailed": True} if (row["confirmed"] or 0) < 0
            else {"arrived": row["confirmed"] or None}
        ) for row in self.db.execute(
            """SELECT a.*,e.deck,r.confirmed FROM plan_assets a
               LEFT JOIN plan_asset_edits e ON e.blob=a.blob AND e.asset=a.id AND e.booth=a.booth
               LEFT JOIN plan_asset_receipts r
               ON r.id=a.id AND r.version=a.blob WHERE a.booth=?
               AND NOT EXISTS (SELECT 1 FROM plan_upload_parts p WHERE p.version=a.blob)
               ORDER BY a.changed,a.id""", (booth,)
        )]

    def supports(self, booth, feature):
        if booth in self.gateway.plan_features:
            return feature in self.gateway.plan_features[booth]
        cached = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
        return bool(cached and feature in json.loads(cached["payload"]).get("features", ()))

    async def verify_card(self, request, device, keys, *, deck=None, pic=None):
        booth, document, item = keys
        if device["online"]:
            snapshot, _ = await self.gateway.plan_exchange(booth, self.gateway.client(request))
        else:
            cached = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
            snapshot = json.loads(cached["payload"]) if cached else {}
        documents = snapshot.get("templates", []) + snapshot.get("rundowns", [])
        if pic and not device["online"]:
            # Only the author may attach files to a card that has not reached
            # the booth yet. Use the validated draft, including removals.
            queued = self.db.execute(
                "SELECT edit FROM plan_pending WHERE booth=? AND document=? AND account=? AND issue=''",
                (booth, document, pic)).fetchone()
            if queued:
                edit = json.loads(queued["edit"])
                draft = edit.get("preview") or edit.get("replace")
                if draft:
                    documents = [draft]
        for doc in documents:
            if doc.get("id") == document and not doc.get("archived"):
                for segment in doc.get("segments", []):
                    for card in segment.get("items", []):
                        if card.get("id") == item and card.get("level") not in ("ITEM_LEVEL_TEMPLATE", 1):
                            if deck and (card.get("presentation") or {}).get("presentationId") != deck:
                                raise web.HTTPConflict(text="This presentation is no longer on the card.")
                            return card_category(snapshot, card)
        raise web.HTTPConflict(text="Card not saved at the booth. Save it before attaching files.")

    def available_bytes(self, booth):
        used, total = self.db.execute("""SELECT coalesce(sum(bytes) FILTER (WHERE booth=?),0),
            coalesce(sum(bytes),0) FROM plan_assets""", (booth,)).fetchone()
        if getattr(self.plan, "canva", None):
            self.plan.canva.cleanup()
            staged, all_staged = self.db.execute("""SELECT coalesce(sum(bytes) FILTER (WHERE booth=?),0),
                coalesce(sum(bytes),0) FROM plan_canva""", (booth,)).fetchone()
            used += staged
            total += all_staged
        local, all_local = self.db.execute("""SELECT coalesce(sum(bytes) FILTER (WHERE booth=?),0),
            coalesce(sum(bytes),0) FROM plan_originals o WHERE blob IS NOT NULL
            AND NOT EXISTS (SELECT 1 FROM plan_assets a WHERE a.booth=o.booth AND a.digest=o.digest
                AND a.bytes=o.bytes AND a.mime=o.mime)""", (booth,)).fetchone()
        used += local
        total += all_local
        reserved, all_reserved = self.uploads.reserved(booth)
        return min(MAX_BOOTH - used - reserved, self.store_limit - total - all_reserved)

    def limit(self, keys, replacing, card_limit=MAX_CARD):
        booth, *_ = keys
        count = self.db.execute(
            "SELECT count(*) FROM plan_assets WHERE booth=? AND document=? AND item=?", keys
        ).fetchone()[0]
        if replacing is None and count >= card_limit:
            raise web.HTTPUnprocessableEntity(text=f"This card has reached its limit of {card_limit} files. Select a file to update.")
        count = self.db.execute("SELECT count(*) FROM plan_assets WHERE booth=?", (booth,)).fetchone()[0]
        if replacing is None and count >= MAX_FILES:
            raise web.HTTPUnprocessableEntity(text="Booth file limit reached. Remove an unused file or update an existing one.")
        previous = replacing["bytes"] if replacing else 0
        return self.available_bytes(booth) + previous

    async def upload(self, request):
        return await self.save_upload(request, self.identity, "myplan")

    async def to_booth(self, request, *, canva=False, library=False):
        gateway = self.gateway
        booth = gateway.booth(request.match_info["id"])
        if not booth or not booth["enabled"] or not gateway.agent_ok(request, booth):
            raise web.HTTPNotFound()
        gateway.spend("media:booth:" + booth["id"], 24, 3600)
        body = await object_body(request)
        if canva:
            from plan_canva_media import select
            file = select(self.plan.canva, booth["id"], body)
        elif library:
            staged = self.library_media.get(booth["id"])
            upload = body.get("upload")
            if not staged or not isinstance(upload, str) or not hmac.compare_digest(staged[0], upload):
                raise web.HTTPNotFound()
            file = LibraryFile(self.root / staged[0], staged[1], staged[2])
        else:
            file = await self.drive.resolve(body)
        if len(self.active) >= 2:
            raise web.HTTPTooManyRequests(text="Another import is running. Try again shortly.")
        token = secrets.token_hex(16)
        self.active.add(token)
        stage = self.root / (token + ".part")
        try:
            if library:
                # The booth fetches a library upload once.
                del self.library_media[booth["id"]]
            size, digest = await self.prepare_remote(file, stage, min(LIMITS[file.ext][1], self.available_bytes(booth["id"])))
            if not library:  # scanned when the Web sent it
                await self.verify_content(stage, file.ext)
            origin = await asyncio.to_thread(file.origin, stage) if canva else ""
            latest = gateway.booth(booth["id"])
            if not latest or not latest["enabled"] or not gateway.agent_ok(request, latest):
                raise web.HTTPForbidden()
            response = web.StreamResponse(headers=NO_STORE | {
                "Content-Type": LIMITS[file.ext][0], "Content-Length": str(size),
                "X-Media-Name": quote(file.name, safe=""), "X-Media-SHA256": digest})
            if origin:
                response.headers["X-Canva-Origin"] = origin
            await response.prepare(request)
            # The receiver can start the next transfer as soon as Content-Length is met.
            # Close the staged file before sending the final block.
            remaining = size
            with stage.open("rb") as source:
                while remaining > BLOCK:
                    chunk = await asyncio.to_thread(source.read, BLOCK)
                    if not chunk:
                        raise ConnectionError("Incomplete media transfer")
                    remaining -= len(chunk)
                    await response.write(chunk)
                last = await asyncio.to_thread(source.read, remaining)
            if len(last) != remaining:
                raise ConnectionError("Incomplete media transfer")
            stage.unlink()
            await response.write_eof(last)
            return response
        finally:
            self.active.discard(token)
            stage.unlink(missing_ok=True)


    async def canva_booth(self, request):
        return await self.to_booth(request, canva=True)

    async def library_booth(self, request):
        return await self.to_booth(request, library=True)

    async def stage_library_media(self, request, booth, check):
        """Keep a picture or video from myPresenter on the Web for the booth's library, not for a card.

        `check` repeats the Web control check and returns its booth. A newer file replaces one the booth
        has not fetched from /agent/library-media."""
        if request.headers.get("Content-Encoding", "identity").lower() != "identity":
            raise web.HTTPUnsupportedMediaType()
        name, extension = upload_name(request)
        if extension not in (".png", ".jpg", ".jpeg", ".webp", ".mp4"):
            raise web.HTTPUnsupportedMediaType(text="Select a picture or MP4 file.")
        maximum = min(LIMITS[extension][1], self.available_bytes(booth))
        if maximum <= 0 or request.content_length and request.content_length > maximum:
            raise web.HTTPRequestEntityTooLarge(max_size=max(0, maximum), actual_size=request.content_length or 0,
                                                text="File too large for the available space. Select a smaller file.")
        self.gateway.spend(f"plan-asset:web:{booth}", 24, 3600)
        if len(self.active) >= 2:
            raise web.HTTPTooManyRequests(headers={"Retry-After": "4"}, text="Other uploads are in progress. Try again when they finish.")
        self.cleanup()
        blob = secrets.token_hex(16)
        stage = self.root / (blob + ".part")
        self.active.add(blob)
        try:
            await self.write(request, stage, extension, maximum)
            await self.verify_content(stage, extension)
            # Control can move to another browser during the upload and the scan.
            if check() != booth:
                raise web.HTTPConflict(text="Control changed during the upload.")
            stage.rename(self.root / blob)
            if previous := self.library_media.get(booth):
                (self.root / previous[0]).unlink(missing_ok=True)
            self.library_media[booth] = (blob, name, extension)
        finally:
            self.active.discard(blob)
            stage.unlink(missing_ok=True)
        return web.json_response({"upload": blob, "name": name}, status=201, headers=NO_STORE)

    async def canva_attach(self, request):
        from plan_canva_media import select
        _, _, keys = self.identity(request)
        file = select(self.plan.canva, keys[0], await object_body(request))
        return await self.save_upload(request, self.identity, "myplan", remote=file)

    async def prepare_remote(self, file, stage, maximum):
        if isinstance(file, DriveFile):
            return await self.drive.download(file, stage, maximum)
        return await file.download(stage, maximum)

    def editor_identity(self, request):
        booth = self.gateway.booth(request.match_info["id"])
        if not booth or not booth["enabled"] or not self.gateway.agent_ok(request, booth):
            raise web.HTTPUnauthorized()
        deck = request.match_info["deck"]
        linked = re.fullmatch(r"plan-deck-([0-9a-f]{32})-([0-9a-f]{32})", deck)
        if not linked and not re.fullmatch(r"deck-[0-9a-f]{16}", deck):
            raise web.HTTPBadRequest()
        prior = self.db.execute("SELECT asset,blob FROM plan_asset_edits WHERE booth=? AND deck=?",
                                (booth["id"], deck)).fetchone()
        ident = prior["asset"] if prior else linked[1] if linked else None
        if ident:
            version = prior["blob"] if prior else linked[2]
            row = self.db.execute("SELECT * FROM plan_assets WHERE booth=? AND id=? AND blob=? AND mime=?",
                                  (booth["id"], ident, version, LIMITS[".pptx"][0])).fetchone()
            if not row:
                raise web.HTTPConflict(text="The PIC replaced or removed this attachment.",
                                       headers={"X-Plan-Edit": "superseded"})
            keys = booth["id"], row["document"], row["item"]
        else:
            keys = (booth["id"], *(unquote(request.headers.get(k, "")) for k in ("X-Plan-Document", "X-Plan-Item")))
            if not all(0 < len(k) <= 96 for k in keys):
                raise web.HTTPBadRequest()
        return booth["id"], {"online": booth["id"] in self.gateway.controls, "asset": ident}, keys

    async def edited(self, request):
        return await self.save_upload(request, self.editor_identity, "mypresenter_edit", deck=request.match_info["deck"])

    async def save_upload(self, request, identity, source, *, remote=None, deck=None, resume=None):
        account, device, keys = identity(request)
        if not deck:
            self.plan.check_live(keys[0], "editRundown", keys[1])
        if self.require_scan and not self.scanner:
            raise web.HTTPServiceUnavailable(text="myPlan cannot scan the file. Try again later.")
        ident = device["asset"] if deck else resume["asset"] if resume else request.match_info.get("asset")
        expected = ('"' + resume["version"] + '"') if resume else request.headers.get("If-Match")
        reserved = resume["bytes"] if resume else 0
        previous = self.attachment(keys, ident) if ident else None
        if previous and not deck and expected != self.etag(previous):
            raise web.HTTPConflict(text="The file changed. Load the latest version.")
        if request.headers.get("Content-Encoding", "identity").lower() != "identity":
            raise web.HTTPUnsupportedMediaType()
        if resume:
            name, extension = checked_name(resume["name"])
        else:
            name, extension = (remote.name, remote.ext) if remote else upload_name(request)
        if deck:
            if extension != ".pptx":
                raise web.HTTPUnsupportedMediaType()
            if previous:
                name = previous["name"]
        if source == "speaker" and extension not in (".pdf", ".pptx", ".png", ".jpg", ".jpeg", ".webp", ".mp4"):
            raise web.HTTPUnsupportedMediaType()
        if source == "mypresenter_web_control" and extension not in (".pdf", ".pptx", ".png", ".jpg", ".jpeg", ".webp", ".mp4"):
            raise web.HTTPUnsupportedMediaType(text="Select a PDF, PPTX, picture or MP4 file.")
        if extension == ".pptx" and not self.supports(keys[0], "pptx"):
            raise web.HTTPUnsupportedMediaType(text="This booth cannot receive PowerPoint files. Export the slides as a PDF.")
        mime, maximum = LIMITS[extension]
        if maximum <= 0 or request.content_length and request.content_length > maximum:
            raise web.HTTPRequestEntityTooLarge(max_size=max(0, maximum), actual_size=request.content_length or 0,
                                                text="File too large for the available space. Select a smaller file.")
        # A guest image set is one submission. Every part is still rate and storage limited.
        if deck:
            self.gateway.spend(f"plan-edit:{account}", 120, 60)
        elif not resume and ("batch" not in request or request["batch"][1] == 0):
            self.gateway.spend(f"plan-asset:{account}", 24, 3600)
        if len(self.active) >= 2:
            raise web.HTTPTooManyRequests(headers={"Retry-After": "4"}, text="Other uploads are in progress. Try again when they finish.")
        self.cleanup()
        blob = secrets.token_hex(16)
        self.active.add(blob)
        stage, final = self.root / (blob + ".part"), self.root / blob
        complete = False
        report = None
        try:
            pic = account if source == "myplan" else None
            category = await self.verify_card(request, device, keys, deck=deck if not previous else None, pic=pic)
            if source == "speaker" and category != "PPT":
                raise web.HTTPConflict(text="Open the latest invitation.")
            if category == "Media" and extension in (".pdf", ".pptx"):
                raise web.HTTPUnsupportedMediaType(text="Use a Presentation card for a PDF or PowerPoint file.")
            # The Web sends pictures and videos only to its own Media card, as a deck to a Presentation card.
            if source == "mypresenter_web_control" and category != "Media" and extension not in (".pdf", ".pptx"):
                raise web.HTTPUnsupportedMediaType(text="Use a Media card for a picture or video.")
            card_limit = MAX_CARD
            if category == "PPT" and self.supports(keys[0], "planMaterials"):
                if mime.startswith("image/"):
                    card_limit = MAX_IMAGE_SLIDES
                elif mime == "video/mp4":
                    # A talk with 15 pictures can still receive its video.
                    pictures = self.db.execute("SELECT count(*) FROM plan_assets WHERE booth=? AND document=? "
                                               "AND item=? AND mime LIKE 'image/%'", keys).fetchone()[0]
                    card_limit = min(MAX_IMAGE_SLIDES, MAX_CARD + pictures)
            if "batch" in request:
                card_limit = self.plan.speakers.capacity(request, card_limit)
            maximum = min(maximum, self.limit(keys, previous, card_limit) + reserved)
            if maximum <= 0 or request.content_length and request.content_length > maximum:
                raise web.HTTPRequestEntityTooLarge(max_size=max(0, maximum), actual_size=request.content_length or 0,
                                                    text="File too large for the available space. Select a smaller file.")
            if resume:
                size, checksum = await asyncio.to_thread(self.uploads.stage, resume, stage)
            elif remote:
                size, checksum = await self.prepare_remote(remote, stage, maximum)
            else:
                size, checksum = await self.write(request, stage, extension, maximum)
            await self.verify_content(stage, extension)
            origin = await asyncio.to_thread(remote.origin, stage) if remote and not isinstance(remote, DriveFile) else ""
            # Permissions or limits can change during upload and scanning.
            if resume:
                report = await self.plan.rehearsal.preflight(keys[0], stage, blob, extension[1:], checksum,
                                                             self.uploads.checking[resume["part"]], bool(previous))
            if remote or resume or source in ("mypresenter_web_control", "speaker") or pic and not device["online"]:
                owner, current, current_keys = identity(request)
                if owner != account or current_keys != keys:
                    raise web.HTTPConflict(text="The attachment changed during the upload.")
                if await self.verify_card(request, current, keys, pic=pic) != category:
                    raise web.HTTPConflict(text="The card changed. Check its category and try again.")
            if deck and not previous:
                await self.verify_card(request, device, keys, deck=deck)
            _, current, current_keys = identity(request)
            if deck and (current_keys != keys or current["asset"] != ident):
                raise web.HTTPConflict(text="The attachment changed during the upload.")
            if not deck:
                self.plan.check_live(keys[0], "editRundown", keys[1])
            if previous and self.attachment(keys, ident)["blob"] != previous["blob"]:
                raise web.HTTPConflict(text="The file changed. Load the latest version.")
            if deck and previous:
                if previous["digest"] == checksum and self.db.execute(
                        "SELECT 1 FROM plan_asset_edits WHERE booth=? AND deck=? AND blob=?",
                        (keys[0], deck, previous["blob"])).fetchone():
                    return web.json_response(self.metadata(dict(previous, deck=deck)), headers=NO_STORE)
                # An autosave can supersede one whose HTTP reply was lost. Only
                # accept its known predecessors within this exact version binding.
                if previous["digest"] not in request.headers.get("X-Base-Digest", "").split(","):
                    raise web.HTTPConflict(text="The PowerPoint source changed.")
            # Identical pixels from a local upload and a linked Canva page have
            # different refresh behavior. Only reuse an exact source match.
            duplicate = None if previous or deck or source == "speaker" else self.db.execute("""
                SELECT a.* FROM plan_assets a LEFT JOIN plan_asset_canva c ON a.blob=c.blob
                WHERE booth=? AND document=? AND item=? AND name=? AND digest=? AND COALESCE(c.origin,'')=?
                AND NOT EXISTS (SELECT 1 FROM plan_upload_parts p WHERE p.version=a.blob)
            """, (*keys, name, checksum, origin)).fetchone()
            if duplicate:
                if resume:
                    with self.db:
                        self.uploads.receipt(resume, self.metadata(duplicate))
                return web.json_response(self.metadata(duplicate), headers=NO_STORE)
            if "batch" in request:
                self.plan.speakers.check_batch(request, checksum)
            if size > self.limit(keys, previous, card_limit) + reserved:
                raise web.HTTPRequestEntityTooLarge(max_size=maximum, actual_size=size,
                                                    text="Storage full. Free up space and try again.")
            stage.replace(final)
            ident = ident or blob
            row = {
                "id": ident, "booth": keys[0], "document": keys[1], "item": keys[2], "blob": blob,
                "name": name, "mime": mime, "bytes": size, "digest": checksum, "changed": int(time.time()),
            }
            try:
                with self.db:
                    if deck:
                        row["deck"] = deck
                    if previous:
                        self.plan.speakers.replacing(previous, row)
                    self.db.execute("""INSERT INTO plan_assets VALUES
                        (:id,:booth,:document,:item,:blob,:name,:mime,:bytes,:digest,:changed)
                        ON CONFLICT(id) DO UPDATE SET blob=excluded.blob,name=excluded.name,mime=excluded.mime,
                        bytes=excluded.bytes,digest=excluded.digest,changed=excluded.changed""", row)
                    if pic:
                        self.db.execute("INSERT INTO plan_push_sources(version,account) VALUES (?,?)", (blob, pic))
                    if deck:
                        self.db.execute("""INSERT INTO plan_asset_edits VALUES (?,?,?,?)
                            ON CONFLICT(booth,deck) DO UPDATE SET blob=excluded.blob""",
                            (keys[0], deck, ident, blob))
                    if resume:
                        self.uploads.receipt(resume, self.metadata(row))
                    if report:
                        self.plan.rehearsal.record(keys[0], blob, checksum, extension[1:], report)
                    if source == "speaker":
                        self.plan.speakers.record(request, row)
                    if origin:
                        self.db.execute("INSERT INTO plan_asset_canva VALUES (?,?)", (blob, origin))
            except BaseException:
                final.unlink(missing_ok=True)
                raise
            complete = True
            if previous:
                current = self.inflight.get(keys[0])
                if current and current[1:] == (ident, previous["blob"]):
                    self.inflight.pop(keys[0], None)
                with suppress(OSError):
                    if deck:
                        (self.root / previous["blob"]).unlink(missing_ok=True)
                    else:
                        os.utime(self.root / previous["blob"], None)
            if report:
                self.plan.speakers.settle(blob)
            else:
                self.plan.rehearsal.media(row, previous=previous)
            if previous:
                self.plan.rehearsal.purge(previous["blob"])
            self.gateway.record(keys[0], "myplan" if source == "speaker" else source, self.gateway.client(request))
            self.gateway.plans_changed(keys[0])
            target = self.gateway.controls.get(keys[0]) if keys[0] in self.gateway.plan_file_booths else None
            if target and not target.closed:
                await self.kick(keys[0], target)
            return web.json_response(self.metadata(row), status=200 if previous else 201, headers=NO_STORE)
        finally:
            self.active.discard(blob)
            if not complete:
                stage.unlink(missing_ok=True)
                if report:
                    self.plan.rehearsal.purge(blob)

    async def verify_content(self, stage, extension):
        await self.scan(stage)
        if extension == ".pptx" and not await asyncio.to_thread(presentation_package, stage):
            raise web.HTTPUnsupportedMediaType(text="Select a valid PPTX file without macros, or export the slides as a PDF.")

    async def scan(self, path):
        if not self.scanner:
            return
        try:
            # The service stores uploads in a private systemd state directory.
            # Stream the staged bytes so clamd does not need access to that directory.
            process = await asyncio.create_subprocess_exec(
                self.scanner, "--stream", "--no-summary", "--", str(path.resolve()),
                stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL,
            )
            try:
                status = await asyncio.wait_for(process.wait(), SCAN_TIMEOUT_SECONDS)
            finally:
                if process.returncode is None:
                    with suppress(ProcessLookupError):
                        process.kill()
                    await process.wait()
        except (OSError, TimeoutError):
            raise web.HTTPServiceUnavailable(text="myPlan cannot scan the file. Try again later.") from None
        if status == 1:
            raise web.HTTPUnprocessableEntity(text="The security scan found a problem. Select a different file.")
        if status != 0:
            raise web.HTTPServiceUnavailable(text="myPlan cannot scan the file. Try again later.")

    @staticmethod
    async def write(request, path, extension, maximum):
        digest, size, header = hashlib.sha256(), 0, bytearray()
        try:
            async with asyncio.timeout(900):
                descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
                with os.fdopen(descriptor, "wb") as file:
                    async for block in request.content.iter_chunked(BLOCK):
                        size += len(block)
                        if size > maximum:
                            raise web.HTTPRequestEntityTooLarge(max_size=maximum, actual_size=size,
                                                                text="File too large. Select a smaller file.")
                        if len(header) < 16:
                            header.extend(block[:16 - len(header)])
                            if len(header) == 16 and not matches_file(header, extension):
                                raise web.HTTPUnsupportedMediaType(text="File type and extension don’t match. Select a file with the correct extension.")
                        digest.update(block)
                        await asyncio.to_thread(file.write, block)
                    if not matches_file(header, extension):
                        raise web.HTTPUnsupportedMediaType(text="File type and extension don’t match. Select a file with the correct extension.")
                    await asyncio.to_thread(file.flush)
                    await asyncio.to_thread(os.fsync, descriptor)
        except TimeoutError:
            raise web.HTTPRequestTimeout(text="The upload took too long. Select the file again.") from None
        return size, digest.hexdigest()

    @staticmethod
    def etag(row):
        return '"' + row["blob"] + '"'

    def response(self, row):
        return web.FileResponse(self.root / row["blob"], headers=NO_STORE | {
            "Content-Type": row["mime"],
            "Content-Disposition": content_disposition_header("attachment", filename=row["name"]),
        })

    async def download(self, request):
        _, _, keys = self.identity(request)
        row = self.attachment(keys, request.match_info["asset"])
        if "version" in request.query and request.query["version"] != row["blob"]:
            raise web.HTTPConflict(text="This file changed. Open Readiness to check the latest copy.")
        return self.response(row)

    async def delete(self, request):
        account, device, keys = self.identity(request)
        booth, document, item = keys
        self.gateway.spend(f"plan-asset-delete:{account}", 60, 600)
        await self.verify_card(request, device, keys, pic=account)
        self.identity(request)
        self.plan.check_live(booth, "editRundown", document)
        row = self.attachment(keys, request.match_info["asset"])
        if request.headers.get("If-Match") != self.etag(row):
            raise web.HTTPConflict(text="File changed. Check the new version before removing it.")
        with self.db:
            self.db.execute("INSERT INTO plan_asset_removals VALUES (?,?,?,?)", (row["id"], booth, document, item))
            self.db.execute("DELETE FROM plan_asset_receipts WHERE id=?", (row["id"],))
            self.db.execute("DELETE FROM plan_assets WHERE id=? AND blob=?", (row["id"], row["blob"]))
        self.plan.rehearsal.purge(row["blob"])
        if ASSET_ID.fullmatch(row["blob"]):
            with suppress(OSError):
                (self.root / row["blob"]).unlink(missing_ok=True)
        current = self.inflight.get(booth)
        if current and current[1] == row["id"]:
            self.inflight.pop(booth, None)
        self.gateway.record(booth, "myplan", self.gateway.client(request))
        self.gateway.plans_changed(booth)
        target = self.gateway.controls.get(booth)
        if target and not target.closed and booth in self.gateway.plan_file_booths:
            await self.kick(booth, target)
        return web.Response(status=204, headers=NO_STORE)

    def removed_at_booth(self, booth, ids):
        if not isinstance(ids, list) or len(ids) > 32 or not all(isinstance(i, str) and ASSET_ID.fullmatch(i) for i in ids):
            return
        with self.db:
            self.db.executemany("DELETE FROM plan_asset_removals WHERE booth=? AND id=?", ((booth, i) for i in ids))

    async def list_for_pic(self, request):
        account = self.plan.account(self.plan.identity(request))
        booth = request.match_info["id"]
        self.plan.paired(booth, account)
        self.gateway.spend(f"plan-asset-status:{account}", 120, 60)
        return web.json_response(self.shelf(booth), headers=NO_STORE)

    def ticket(self, booth, asset, digest, version, expiry):
        return expiry + "." + self.gateway.digest("plan-file", booth, f"{asset}:{digest}:{version}:{expiry}")

    def metadata_pending(self, booth):
        return bool(self.db.execute(
            "SELECT 1 FROM plan_pending WHERE booth=? AND issue='' LIMIT 1", (booth,)
        ).fetchone() and self.plan.ready_transfers({booth}))

    async def kick(self, booth, control):
        sync = self.plan.file_sync
        await sync.announce(booth, control)
        if self.plan.speakers.live(booth):
            self.inflight.pop(booth, None)
            sync.activity.pop(booth, None)
            return
        if self.metadata_pending(booth):
            sync.deferred.add(booth)
            return
        sync.deferred.discard(booth)
        now = int(time.time())
        current = self.inflight.get(booth)
        if current and current[0] > now:
            return
        row = self.db.execute("""
            SELECT a.*,e.deck FROM plan_assets a
            LEFT JOIN plan_asset_edits e ON e.blob=a.blob AND e.asset=a.id AND e.booth=a.booth
            LEFT JOIN plan_asset_receipts r ON r.id=a.id AND r.version=a.blob
            WHERE a.booth=? AND coalesce(r.confirmed,0) BETWEEN ? AND 0
            AND NOT EXISTS (SELECT 1 FROM plan_pending d WHERE d.booth=a.booth
                            AND d.document=a.document AND d.issue='')
            AND NOT EXISTS (SELECT 1 FROM plan_upload_parts p WHERE p.version=a.blob)
            ORDER BY a.changed,a.id LIMIT 1
        """, (booth, -now)).fetchone()
        if not row:
            self.inflight.pop(booth, None)
            if "fileRemoval" in self.gateway.plan_features.get(booth, ()):
                pending = [dict(entry) for entry in self.db.execute(
                    "SELECT id,document,item FROM plan_asset_removals WHERE booth=? ORDER BY rowid LIMIT 32", (booth,)
                )]
                if pending:
                    with suppress(ConnectionError):
                        await control.send_json({"event": "plan_files_removed", "files": pending})
            return
        expiry = now + TRANSFER_SECONDS
        # A busy booth can miss the offer while finishing another transfer.
        # Extend the lease only when it actually starts the download.
        self.inflight[booth] = (now + 18, row["id"], row["blob"])
        link = self.db.execute("SELECT origin FROM plan_asset_canva WHERE blob=?", (row["blob"],)).fetchone()
        transfer = self.metadata(row) | ({"canva": link["origin"]} if link else {}) | {
            "ticket": self.ticket(booth, row["id"], row["digest"], row["blob"], str(expiry)),
        }
        try:
            await control.send_json({"event": "plan_file", "transfer": transfer})
        except (ConnectionError, RuntimeError):
            self.inflight.pop(booth, None)

    def booth_asset(self, request):
        booth = self.gateway.booth(request.match_info["id"])
        if not booth or not booth["enabled"] or not self.gateway.agent_ok(request, booth):
            raise web.HTTPUnauthorized()
        asset, revision = request.match_info["asset"], request.match_info["digest"]
        row = self.db.execute("SELECT * FROM plan_assets WHERE booth=? AND id=? AND digest=?",
                              (booth["id"], asset, revision)).fetchone()
        if not row:
            raise web.HTTPNotFound()
        ticket = request.headers.get("X-Plan-File-Ticket", "")
        expiry, _, signature = ticket.partition(".")
        if (not re.fullmatch(r"[0-9]{1,12}", expiry) or len(signature) != 64 or int(expiry) <= int(time.time())
                or not hmac.compare_digest(ticket, self.ticket(booth["id"], asset, revision, row["blob"], expiry))):
            raise web.HTTPUnauthorized()
        return booth, row

    async def booth_download(self, request):
        booth, row = self.booth_asset(request)
        current = self.inflight.get(booth["id"])
        if current and current[1:] == (row["id"], row["blob"]):
            self.inflight[booth["id"]] = (int(time.time()) + TRANSFER_SECONDS, row["id"], row["blob"])
        return self.response(row)

    async def receipt(self, request):
        booth, row = self.booth_asset(request)
        current = self.inflight.get(booth["id"])
        if request.headers.get("X-Plan-File-Result") == "failed":
            if current and current[1:] == (row["id"], row["blob"]):
                with self.db:
                    self.db.execute("INSERT OR REPLACE INTO plan_asset_receipts VALUES (?,?,?)", (
                        row["id"], row["blob"], -int(time.time()) - 65,
                    ))
                self.inflight.pop(booth["id"], None)
                self.gateway.plans_changed(booth["id"])
        elif request.headers.get("X-Plan-File-Result") == "confirmed":
            with self.db:
                now = int(time.time())
                self.db.execute("""INSERT INTO plan_asset_receipts VALUES (?,?,?)
                    ON CONFLICT(id) DO UPDATE SET version=excluded.version, confirmed=excluded.confirmed
                    WHERE version<>excluded.version OR confirmed<=0""", (row["id"], row["blob"], now))
                self.push.confirmed(row, now)
            self.gateway.plans_changed(booth["id"])
            if current and current[1:] == (row["id"], row["blob"]):
                # The booth reads this HTTP response before releasing its file
                # worker. A WebSocket offer sent first is discarded as busy.
                response = web.Response(status=204, headers=NO_STORE)
                try:
                    await response.prepare(request)
                    await response.write_eof()
                    # Give the receiver one dispatch turn across the two connections.
                    await asyncio.sleep(0.1)
                finally:
                    if self.inflight.get(booth["id"]) == current:
                        self.inflight.pop(booth["id"], None)
                if (target := self.gateway.controls.get(booth["id"])) and not target.closed:
                    await self.kick(booth["id"], target)
                return response
        else:
            raise web.HTTPBadRequest()
        return web.Response(status=204, headers=NO_STORE)

    def routes(self, app):
        self.uploads.routes(app)
        self.push.routes(app)
        app.router.add_get("/plan/api/booths/{id}/attachments", self.list_for_pic)
        collection = "/plan/api/booths/{id}/documents/{doc}/items/{item}/attachments"
        app.router.add_post("/plan/api/booths/{id}/drive", self.drive.preview)
        app.router.add_post(collection + "/drive", self.drive.attach)
        app.router.add_put(collection + "/{asset}/drive", self.drive.attach)
        app.router.add_post("/agent/drive/{id}", self.to_booth)
        app.router.add_post("/agent/canva-media/{id}", self.canva_booth)
        app.router.add_post("/agent/library-media/{id}", self.library_booth)
        app.router.add_post(collection + "/canva", self.canva_attach)
        app.router.add_put(collection + "/{asset}/canva", self.canva_attach)
        app.router.add_post(collection, self.upload)
        app.router.add_put(collection + "/{asset}", self.upload)
        app.router.add_get(collection + "/{asset}", self.download)
        app.router.add_delete(collection + "/{asset}", self.delete)
        app.router.add_put("/agent/plan-files/{id}/edited/{deck}", self.edited)
        app.router.add_get("/agent/plan-files/{id}/{asset}/{digest}", self.booth_download)
        app.router.add_post("/agent/plan-files/{id}/{asset}/{digest}/receipt", self.receipt)
