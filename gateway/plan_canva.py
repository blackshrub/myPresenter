"""Prepare public Canva links without an online booth. Only the paired agent downloads media."""

import asyncio
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import signal
import shutil
import tempfile
import time

from aiohttp import web

from plan_assets import MIB, NO_STORE


class CanvaPackages:
    def __init__(self, plan):
        self.plan = plan
        self.db = plan.db
        self.worker = os.getenv("MP_PLAN_CANVA_WORKER")
        if self.worker and (not Path(self.worker).is_absolute() or not os.access(self.worker, os.X_OK)):
            raise ValueError("MP_PLAN_CANVA_WORKER must be an executable absolute path")
        self.root = plan.assets.root / "canva"
        self.root.mkdir(mode=0o700, exist_ok=True)
        self.slot = asyncio.Semaphore(2)
        self.last_cleanup = 0
        self.db.execute("""CREATE TABLE IF NOT EXISTS plan_canva (
            id TEXT PRIMARY KEY, booth TEXT NOT NULL REFERENCES booths(id), name TEXT NOT NULL,
            source TEXT NOT NULL, version TEXT, bytes INTEGER NOT NULL, digest TEXT NOT NULL, prepared INTEGER NOT NULL
        )""")
        self.db.execute("CREATE INDEX IF NOT EXISTS plan_canva_booth ON plan_canva(booth, source, version)")

    def available(self, booth, online):
        if not self.worker or self.plan.assets.require_scan and not self.plan.assets.scanner:
            return False
        if online:
            return "canvaPackages" in self.plan.gateway.plan_features.get(booth, ())
        cached = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
        # A saved rundown can take a new presentation while its PC is off.
        # A previous version of the PC may never have advertised package support.
        snapshot = json.loads(cached["payload"]) if cached else {}
        return bool(snapshot.get("planCategories") or "canvaPackages" in snapshot.get("features", ()))

    def check_delivery(self, booth, snapshot, edit):
        """Use the connected receiver's capabilities, never the saved snapshot's."""
        if "canvaPackages" in self.plan.gateway.plan_features.get(booth, ()):
            return
        known = {p["id"] for p in snapshot.get("presentations", [])}
        for segment in edit.get("replace", {}).get("segments", ()):
            for item in segment.get("items", ()):
                target = item.get("presentation", {}).get("presentationId", "")
                if target not in known and re.fullmatch(r"canva-p[a-f0-9]{32}", target):
                    # The sync worker keeps this revision queued for automatic retry.
                    raise web.HTTPServiceUnavailable(text="Update myPresenter at the booth to receive Canva slides.")

    @property
    def media_enabled(self):
        return bool(self.worker and (self.plan.assets.scanner or not self.plan.assets.require_scan)
                    and shutil.which("ffprobe") and shutil.which("ffmpeg"))

    def include(self, booth, snapshot):
        # Only preparation of an edit may resolve a staged link. Keep the real
        # booth library separate so the PIC sees when the transfer is complete.
        existing = {p["id"] for p in snapshot.get("presentations", [])}
        saved = [{"id": row["id"], "name": row["name"], "library": "PPT"}
                 for row in self.db.execute("SELECT id,name FROM plan_canva WHERE booth=?", (booth,))
                 if row["id"] not in existing]
        if not saved:
            return snapshot
        return snapshot | {"presentations": [*snapshot.get("presentations", []), *saved]}

    def cleanup(self):
        now = int(time.time())
        if now - self.last_cleanup < 3600:
            return
        # Keep unsent material for as long as it is in the plan. After a
        # booth receipt, only the local copy needs to stay in the library.
        expired = self.db.execute("""SELECT id FROM plan_canva c WHERE prepared < ?
            AND NOT EXISTS(SELECT 1 FROM plan_speakers g WHERE g.booth=c.booth AND g.canva=c.id)
            AND NOT EXISTS(SELECT 1 FROM plan_pending p WHERE p.booth=c.booth AND instr(p.edit,c.id)>0)
            AND NOT EXISTS(SELECT 1 FROM plan_snapshots s WHERE s.booth=c.booth AND instr(s.payload,c.id)>0
                AND NOT EXISTS(SELECT 1 FROM json_each(s.payload,'$.presentations') AS p
                    WHERE json_extract(p.value,'$.id')=c.id))""", (now - 7*86400,)).fetchall()
        with self.db:
            self.db.executemany("DELETE FROM plan_canva WHERE id=?", [(row["id"],) for row in expired])
        for row in expired:
            self.plan.rehearsal.purge(row["id"])
            (self.root / row["id"]).unlink(missing_ok=True)
        self.last_cleanup = now

    def frame_rate(self, booth):
        row = self.db.execute("SELECT rate FROM booth_frame_rates WHERE booth=?", (booth,)).fetchone()
        # Legacy booths have no rate history. Preserve all available source frames.
        return row["rate"] if row else "60"

    async def prepare(self, booth, link, progress, *, media=False):
        async with self.slot:
            try:
                self.cleanup()
                ident = "canva-p" + secrets.token_hex(16)
                with tempfile.TemporaryDirectory(dir=self.root) as tmp, tempfile.TemporaryDirectory(prefix="cv-") as runtime:
                    job = Path(tmp).resolve()
                    # No booth secrets, cookies or gateway credentials in the browser process.
                    env = {k: os.environ[k] for k in ("PATH", "LD_LIBRARY_PATH", "LANG") if k in os.environ}
                    env.update(HOME=str(job), TMPDIR=runtime, XDG_RUNTIME_DIR=runtime)
                    process = await asyncio.create_subprocess_exec(
                        self.worker, ident, self.frame_rate(booth), cwd=job, env=env, start_new_session=True,
                        stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
                    result = {}
                    try:
                        async with asyncio.timeout(310):
                            process.stdin.write(link.encode())
                            process.stdin.close()
                            async for line in process.stdout:
                                result = json.loads(line)
                                if "completed" in result:
                                    progress.update(completed=result["completed"], total=result["total"])
                            code = await process.wait()
                    finally:
                        if process.returncode is None:
                            try:
                                os.killpg(process.pid, signal.SIGKILL)
                            except ProcessLookupError:
                                pass
                            await process.wait()
                    if result.get("error") == "Canva: link":
                        return {"error": "In Canva, select Share → Public view link → Copy link."}
                    if code or not result.get("pages"):
                        return {"error": "Cannot open every slide without signing in. Check the public view link."}
                    file = job / "ready"
                    size = file.stat().st_size
                    if not 0 < size <= 1536*MIB:
                        return {"error": "The prepared slides exceed the size limit."}
                    await self.plan.assets.scan(file)

                    def checksum():
                        with file.open("rb") as stream:
                            return hashlib.file_digest(stream, "sha256").hexdigest()
                    digest = await asyncio.to_thread(checksum)
                    if size > self.plan.assets.available_bytes(booth):
                        return {"error": "The booth has insufficient space for these slides."}
                    name = result["name"][:160]
                    version = str(result["version"]) if result.get("version") is not None else None
                    if media:
                        from plan_canva_media import preview
                        choices = await asyncio.to_thread(preview, job, ident, name)
                    file.replace(self.root / ident)
                    with self.db:
                        self.db.execute("INSERT INTO plan_canva VALUES (?,?,?,?,?,?,?,?)",
                                        (ident, booth, name, result["source"], version, size, digest, int(time.time())))
                    if media:
                        return choices
                    self.plan.rehearsal.queue(booth, ident, digest, "canva")
                    return {"presentation": {"id": ident, "library": "PPT", "name": name, "syncing": True},
                            "pages": result["pages"], "clips": result["clips"], "review": result["review"]}
            except (TimeoutError, OSError, ValueError, KeyError, web.HTTPException):
                return {"error": "myPlan could not prepare all slides. Check the public view link and try again."}

    async def download(self, request):
        booth = self.plan.gateway.booth(request.match_info["id"])
        if not booth or not booth["enabled"] or not self.plan.gateway.agent_ok(request, booth):
            raise web.HTTPUnauthorized()
        key = request.match_info["key"]
        if re.fullmatch(r"canva-p[a-f0-9]{32}", key):
            row = self.db.execute("SELECT * FROM plan_canva WHERE booth=? AND id=?", (booth["id"], key)).fetchone()
        elif re.fullmatch(r"[a-f0-9]{64}-[0-9]{1,20}", key):
            row = self.db.execute("""SELECT * FROM plan_canva WHERE booth=? AND source=? AND version=?
                ORDER BY prepared DESC LIMIT 1""", (booth["id"], *key.split("-"))).fetchone()
        else:
            raise web.HTTPNotFound()
        if not row:
            raise web.HTTPNotFound()
        return web.FileResponse(self.root / row["id"], headers=NO_STORE | {
            "Content-Type": "application/octet-stream", "X-Canva-SHA256": row["digest"]})
