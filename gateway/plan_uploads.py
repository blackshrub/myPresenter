"""Resumable PIC uploads. SQLite records only file offsets flushed to disk."""

import asyncio
import hashlib
import json
import os
import re
import secrets
import time
import unicodedata
from contextlib import suppress
from pathlib import Path

from aiohttp import web

from access import object_body
from plan_assets import ASSET_ID, LIMITS, MAX_IMAGE_SLIDES, MIB, NO_STORE, checked_name, matches_file

SHA256 = re.compile(r"[a-f0-9]{64}\Z")
CHUNK_BYTES = MIB
LIFETIME = 72 * 3600


class Uploads:
    def __init__(self, assets):
        self.assets = assets
        self.plan = assets.plan
        self.db = assets.db
        self.root = assets.root / "uploads"
        self.root.mkdir(mode=0o700, exist_ok=True)
        self.busy = set()
        self.checking = {}
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_transfers (
                account TEXT NOT NULL, upload TEXT NOT NULL, part TEXT UNIQUE NOT NULL,
                booth TEXT NOT NULL REFERENCES booths(id), document TEXT NOT NULL, item TEXT NOT NULL,
                name TEXT NOT NULL, bytes INTEGER NOT NULL, digest TEXT NOT NULL,
                asset TEXT NOT NULL, version TEXT NOT NULL,
                offset INTEGER NOT NULL DEFAULT 0, result TEXT, touched INTEGER NOT NULL,
                PRIMARY KEY(account,upload));
            CREATE INDEX IF NOT EXISTS plan_transfer_expiry ON plan_transfers(touched);
        """)
        self.cleanup()

    def cleanup(self):
        cutoff = int(time.time()) - LIFETIME
        with self.db:
            for row in self.db.execute("SELECT part FROM plan_transfers WHERE touched<?", (cutoff,)).fetchall():
                if row["part"] not in self.busy:
                    self.db.execute("DELETE FROM plan_transfers WHERE part=?", (row["part"],))
        needed = {r[0] for r in self.db.execute("SELECT part FROM plan_transfers WHERE result IS NULL")}
        for path in self.root.iterdir():
            if ASSET_ID.fullmatch(path.name) and path.name not in needed and path.name not in self.busy:
                with suppress(OSError):
                    path.unlink()

    def reserved(self, booth):
        return self.db.execute("""SELECT coalesce(sum(bytes) FILTER (WHERE booth=?),0), coalesce(sum(bytes),0)
                                  FROM plan_transfers WHERE result IS NULL""", (booth,)).fetchone()

    def status(self, row, code=200):
        data = {"upload": row["upload"], "offset": row["offset"], "bytes": row["bytes"],
                "sha256": row["digest"], "chunkBytes": CHUNK_BYTES, "expires": row["touched"] + LIFETIME}
        if row["result"]:
            data["attachment"] = json.loads(row["result"])
        elif row["part"] in self.checking:
            data["checking"] = self.checking[row["part"]]
        return web.json_response(data, status=code, headers=NO_STORE)

    def lookup(self, account, keys, upload):
        return self.db.execute("""SELECT * FROM plan_transfers WHERE account=? AND upload=?
                                  AND booth=? AND document=? AND item=?""", (account, upload, *keys)).fetchone()

    async def begin(self, request):
        data = await object_body(request)
        account, device, keys = self.assets.identity(request)
        upload, size, digest = data.get("upload"), data.get("bytes"), data.get("sha256")
        name, asset, version = data.get("name"), data.get("asset", ""), data.get("version", "")
        if (not isinstance(upload, str) or not ASSET_ID.fullmatch(upload) or not isinstance(digest, str)
                or not SHA256.fullmatch(digest) or type(size) is not int or size <= 0 or not isinstance(name, str)
                or not isinstance(asset, str) or not isinstance(version, str)
                or (asset or version) and not (ASSET_ID.fullmatch(asset) and ASSET_ID.fullmatch(version))):
            raise web.HTTPBadRequest()
        name, ext = checked_name(unicodedata.normalize("NFC", name))
        fields = (name, size, digest, asset, version)
        old = self.db.execute("SELECT * FROM plan_transfers WHERE account=? AND upload=?", (account, upload)).fetchone()
        if old:
            if tuple(old[k] for k in ("booth", "document", "item", "name", "bytes", "digest", "asset", "version")) != keys + fields:
                raise web.HTTPConflict(text="Use a new upload ID for a different file.")
            return self.status(old)
        self.plan.check_live(keys[0], "editRundown", keys[1])
        self.assets.gateway.spend(f"plan-asset:{account}", 24, 3600)
        if self.assets.require_scan and not self.assets.scanner:
            raise web.HTTPServiceUnavailable(text="myPlan cannot scan the file. Try again later.")
        if ext == ".pptx" and not self.assets.supports(keys[0], "pptx"):
            raise web.HTTPUnsupportedMediaType(text="Export the slides as a PDF.")
        category = await self.assets.verify_card(request, device, keys, pic=account)
        self.assets.identity(request)
        if category == "Media" and ext in (".pdf", ".pptx"):
            raise web.HTTPUnsupportedMediaType(text="Use a Presentation card for a PDF or PowerPoint file.")
        self.plan.check_live(keys[0], "editRundown", keys[1])
        previous = self.assets.attachment(keys, asset) if asset else None
        if previous and previous["blob"] != version:
            raise web.HTTPConflict(text="The file changed. Load the latest version.")
        maximum = min(LIMITS[ext][1], self.assets.limit(keys, previous, MAX_IMAGE_SLIDES),
                      self.assets.available_bytes(keys[0]))
        if size > maximum:
            raise web.HTTPRequestEntityTooLarge(max_size=max(0, maximum), actual_size=size)
        part = secrets.token_hex(16)
        with self.db:
            inserted = self.db.execute("""INSERT OR IGNORE INTO plan_transfers
                (account,upload,part,booth,document,item,name,bytes,digest,asset,version,touched)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?)""", (account, upload, part, *keys, *fields, int(time.time())))
            if not inserted.rowcount:
                raise web.HTTPConflict(text="Check the existing upload before starting again.")
        return self.status(self.lookup(account, keys, upload), 201)

    @staticmethod
    def append(path, offset, chunk):
        # A process might have stopped between fsync and COMMIT.
        with path.open("r+b" if offset or path.exists() else "xb") as file:
            if file.seek(0, os.SEEK_END) < offset:
                raise web.HTTPConflict(text="This upload is unavailable. Start a new upload.")
            file.truncate(offset)
            file.seek(offset)
            file.write(chunk)
            file.flush()
            os.fsync(file.fileno())

    async def patch(self, request, row):
        expected = request.headers.get("X-Chunk-SHA256", "")
        if request.headers.get("Upload-Offset") != str(row["offset"]) or row["result"]:
            raise web.HTTPConflict(text="Read the confirmed upload offset and try again.")
        if request.headers.get("Content-Encoding", "identity").lower() != "identity":
            raise web.HTTPUnsupportedMediaType()
        if not SHA256.fullmatch(expected):
            raise web.HTTPBadRequest()
        try:
            async with asyncio.timeout(90):
                chunk = await request.clone(client_max_size=CHUNK_BYTES+1).read()
        except TimeoutError:
            raise web.HTTPRequestTimeout() from None
        if not chunk or len(chunk) > min(CHUNK_BYTES, row["bytes"] - row["offset"]):
            raise web.HTTPBadRequest(text="Invalid chunk length.")
        if hashlib.sha256(chunk).hexdigest() != expected:
            raise web.HTTPUnprocessableEntity(text="The chunk checksum does not match. Send this chunk again.")
        if not row["offset"] and len(chunk) >= 16 and not matches_file(chunk[:16], Path(row["name"]).suffix.lower()):
            raise web.HTTPUnsupportedMediaType()
        self.assets.identity(request)
        self.plan.check_live(row["booth"], "editRundown", row["document"])
        await asyncio.to_thread(self.append, self.root / row["part"], row["offset"], chunk)
        with self.db:
            self.db.execute("UPDATE plan_transfers SET offset=offset+?, touched=? WHERE part=?",
                            (len(chunk), int(time.time()), row["part"]))

    def stage(self, row, path):
        part = self.root / row["part"]
        if not part.is_file() or part.stat().st_size != row["bytes"]:
            raise web.HTTPConflict(text="This upload is incomplete. Start a new upload.")
        with part.open("rb") as file:
            if not matches_file(file.read(16), Path(row["name"]).suffix.lower()):
                raise web.HTTPUnsupportedMediaType()
            file.seek(0)
            if hashlib.file_digest(file, "sha256").hexdigest() != row["digest"]:
                raise web.HTTPUnprocessableEntity(text="File checksum mismatch. Select the original file again.")
        # Keep the acknowledged bytes until the attachment and receipt commit together.
        os.link(part, path)
        return row["bytes"], row["digest"]

    def receipt(self, row, metadata):
        self.db.execute("UPDATE plan_transfers SET result=?, touched=? WHERE part=?",
                        (json.dumps(metadata), int(time.time()), row["part"]))

    async def transfer(self, request):
        account, _, keys = self.assets.identity(request)
        upload = request.match_info["upload"]
        row = self.lookup(account, keys, upload)
        if not row:
            raise web.HTTPNotFound()
        part = row["part"]
        if request.method == "GET" or row["result"] and request.method == "POST":
            return self.status(row)
        if part in self.busy or len(self.busy) >= 8:
            raise web.HTTPTooManyRequests(headers={"Retry-After": "1"})
        self.busy.add(part)
        try:
            if request.method == "DELETE":
                if row["result"]:
                    raise web.HTTPConflict(text="File already attached. Review it on its card.")
                with self.db:
                    self.db.execute("DELETE FROM plan_transfers WHERE part=?", (part,))
                (self.root / part).unlink(missing_ok=True)
                return web.Response(status=204, headers=NO_STORE)
            self.plan.check_live(keys[0], "editRundown", keys[1])
            if request.method == "PATCH":
                await self.patch(request, row)
            else:
                if row["offset"] != row["bytes"]:
                    raise web.HTTPConflict(text="Continue the upload before checking the file.")
                self.checking[part] = {}
                await self.assets.save_upload(request, self.assets.identity, "myplan", resume=row)
                (self.root / part).unlink(missing_ok=True)
            return self.status(self.lookup(account, keys, upload))
        finally:
            self.busy.remove(part)
            self.checking.pop(part, None)

    def routes(self, app):
        base = "/plan/api/booths/{id}/documents/{doc}/items/{item}/uploads"
        app.router.add_post(base, self.begin)
        for method in ("GET", "PATCH", "DELETE"):
            app.router.add_route(method, base + "/{upload}", self.transfer)
        app.router.add_post(base + "/{upload}/complete", self.transfer)
