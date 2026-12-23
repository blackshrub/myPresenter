"""Booth-owned originals. Only the booth supplies file contents. PIC reads an exact copy."""
from pathlib import Path
import hashlib
import re
from uuid import uuid4

from aiohttp import web
from access import object_body
from plan_assets import LIMITS, MAX_FILES, NO_STORE, checked_name

SOURCE = re.compile(r"(?:deck-[a-f0-9]{16}|plan-deck-[a-f0-9]{32}-[a-f0-9]{32}|media-[a-f0-9]{64})\Z")


def media_source(path):
    return "media-" + hashlib.sha256(path.encode()).hexdigest()


class Originals:
    def __init__(self, plan):
        self.plan, self.db, self.assets = plan, plan.db, plan.assets
        self.writing = set()
        self.db.execute("""CREATE TABLE IF NOT EXISTS plan_originals (
            booth TEXT NOT NULL REFERENCES booths(id) ON DELETE CASCADE, source TEXT NOT NULL,
            revision TEXT NOT NULL, digest TEXT NOT NULL, bytes INTEGER NOT NULL,
            name TEXT NOT NULL, mime TEXT NOT NULL, blob TEXT UNIQUE, PRIMARY KEY(booth,source))""")

    def agent(self, request, *, starting=False):
        booth = request.match_info["id"]
        gateway = self.plan.gateway
        if not gateway.agent_ok(request, gateway.booth(booth)) or not self.plan.library.permitted(booth):
            raise web.HTTPForbidden()
        if booth not in gateway.controls or self.plan.speakers.live(booth) or (
                self.assets.require_scan and not self.assets.scanner):
            raise web.HTTPServiceUnavailable()
        if starting and self.assets.metadata_pending(booth):
            raise web.HTTPServiceUnavailable()
        return booth

    def reuse(self, booth, digest, size, mime):
        # Attachments are verified before publication and replaced with a new
        # blob, never overwritten. Independent names allow either owner to delete.
        existing = self.db.execute("""SELECT blob FROM plan_assets a WHERE booth=? AND digest=?
            AND bytes=? AND mime=? AND NOT EXISTS
            (SELECT 1 FROM plan_upload_parts p WHERE p.version=a.blob) LIMIT 1""",
            (booth, digest, size, mime)).fetchone()
        if existing:
            original = self.assets.root / existing["blob"]
            blob = uuid4().hex
            try:
                if original.is_file() and original.stat().st_size == size:
                    (self.assets.root / blob).hardlink_to(original)
                    return blob
            except OSError:
                pass  # A filesystem without hard links can still receive a copy.

    async def manifest(self, request):
        booth = self.agent(request, starting=True)
        gateway = self.plan.gateway
        gateway.spend(f"original-index:{booth}", 60, 60)
        files = (await object_body(request.clone(client_max_size=3 * 1024 * 1024))).get("files")
        if not isinstance(files, list) or len(files) > MAX_FILES:
            raise web.HTTPBadRequest()
        entries = {}
        for f in files:
            if not isinstance(f, dict) or not isinstance(f.get("name"), str):
                raise web.HTTPBadRequest()
            name, ext = checked_name(f["name"])
            mime, maximum = LIMITS[ext]
            key, digest, size, rev = (f.get(k) for k in ("source", "digest", "bytes", "revision"))
            if (not isinstance(key, str) or not SOURCE.fullmatch(key) or key in entries
                    or not isinstance(digest, str) or not re.fullmatch("[a-f0-9]{64}", digest)
                    or type(size) is not int or not 0 < size <= maximum
                    or not isinstance(rev, str) or not re.fullmatch("[0-9]{1,20}", rev)
                    or key.startswith("media-") == (ext in (".pdf", ".pptx"))):
                raise web.HTTPBadRequest()
            entries[key] = rev, digest, size, name, mime
        self.agent(request)
        before = {r["source"]: r for r in self.db.execute("SELECT * FROM plan_originals WHERE booth=?", (booth,))}
        removed = set(before) - set(entries)
        wanted, changed, obsolete = [], bool(removed), [before[k]["blob"] for k in removed]
        with self.db:
            self.db.executemany("DELETE FROM plan_originals WHERE booth=? AND source=?", ((booth, k) for k in removed))
            for key, values in entries.items():
                old = before.get(key)
                blob = old and old["blob"]
                if blob and (values[1:3] != (old["digest"], old["bytes"]) or values[4] != old["mime"]
                             or not (self.assets.root / blob).is_file()):
                    obsolete.append(blob)
                    blob = None
                if not blob:
                    blob = self.reuse(booth, values[1], values[2], values[4])
                if not blob:
                    wanted.append(key)
                if old and (*values, blob) == tuple(old[k] for k in ("revision", "digest", "bytes", "name", "mime", "blob")):
                    continue
                self.db.execute("INSERT OR REPLACE INTO plan_originals VALUES (?,?,?,?,?,?,?,?)",
                                (booth, key, *values, blob))
                changed = True
        for blob in filter(None, obsolete):
            (self.assets.root / blob).unlink(missing_ok=True)
        if changed:
            self.plan.library.request(booth)
            gateway.plans_changed(booth)
        return web.json_response({"wanted": wanted}, headers=NO_STORE)

    async def upload(self, request):
        booth = self.agent(request, starting=True)
        source = request.match_info["source"]
        digest = request.headers.get("X-Content-SHA256", "")
        args = booth, source, digest
        row = self.db.execute("SELECT * FROM plan_originals WHERE booth=? AND source=? AND digest=?", args).fetchone()
        if not row or booth in self.writing:
            raise web.HTTPConflict()
        if row["blob"]:
            return web.Response(status=204)
        if row["bytes"] > self.assets.available_bytes(booth):
            raise web.HTTPInsufficientStorage()
        self.writing.add(booth)
        blob = uuid4().hex
        path = self.assets.root / blob
        self.assets.active.add(blob)
        saved = False
        try:
            ext = Path(row["name"]).suffix.lower()
            if await self.assets.write(request, path, ext, row["bytes"]) != (row["bytes"], digest):
                raise web.HTTPUnprocessableEntity()
            await self.assets.verify_content(path, ext)
            self.agent(request)
            if row["bytes"] > self.assets.available_bytes(booth):
                raise web.HTTPInsufficientStorage()
            with self.db:
                if not self.db.execute("""UPDATE plan_originals SET blob=?
                    WHERE booth=? AND source=? AND digest=? AND blob IS NULL AND mime=? AND bytes=?""",
                    (blob, *args, row["mime"], row["bytes"])).rowcount:
                    raise web.HTTPConflict()
            saved = True
            self.plan.gateway.plans_changed(booth)
            return web.Response(status=201)
        finally:
            self.writing.discard(booth)
            self.assets.active.discard(blob)
            if not saved:
                path.unlink(missing_ok=True)

    def include(self, booth, docs, media):
        sources = {p["id"]: p for p in docs if p.get("library") == "PPT"}
        sources.update((a.pop("source"), a) for a in media)
        for row in self.db.execute("SELECT * FROM plan_originals WHERE booth=?", (booth,)):
            target = sources.get(row["source"])
            if target is not None and str(target.get("revision", 0)) == row["revision"]:
                target["original"] = {"name": row["name"], "bytes": row["bytes"], "version": row["blob"]}

    async def download(self, request):
        booth = request.match_info["id"]
        self.plan.paired(booth, self.plan.account(self.plan.identity(request)))
        row = self.db.execute("SELECT * FROM plan_originals WHERE booth=? AND blob=?",
                              (booth, request.match_info["version"])).fetchone()
        if not row:
            raise web.HTTPNotFound()
        cache = self.plan.library.cached(booth)
        if row["source"].startswith("media-"):
            if not any(a["source"] == row["source"] for a in self.plan.library.media(booth)):
                raise web.HTTPNotFound()
        elif not any(p["id"] == row["source"] and p.get("library") == "PPT"
                     and str(p.get("revision", 0)) == row["revision"] for p in cache.get("presentations", [])):
            raise web.HTTPNotFound()
        return self.assets.response(row)

    def routes(self, app):
        app.router.add_post("/agent/plan-files/{id}/library", self.manifest)
        app.router.add_put("/agent/plan-files/{id}/library/{source}", self.upload)
        app.router.add_get("/plan/api/booths/{id}/originals/{version}", self.download)
