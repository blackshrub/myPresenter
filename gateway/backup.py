"""One recoverable service, one current text library, and one expiring move per booth."""
import asyncio
import errno
import hashlib
import hmac
import json
import logging
import os
import re
import secrets
import shutil
import time
from contextlib import suppress
from pathlib import Path

from aiohttp import web

BLOCK = 4 * 1024 * 1024
MOVE_SECONDS = 6 * 3600
STAGE_SECONDS = 24 * 3600
DISK_MARGIN = 1024 ** 3
HASH = re.compile("[0-9a-f]{64}")
ID = re.compile("[A-Z0-9]{12,24}")
AGENT = re.compile("[A-Za-z0-9_-]{32,128}")
PRIVATE = {"Cache-Control": "no-store"}


def reply(**kw):
    return web.json_response(kw, headers=PRIVATE)


def store_block(tmp, data):
    with tmp.open("wb") as handle:
        handle.write(data)
        handle.flush()
        os.fsync(handle.fileno())


async def read(request, limit):
    buf = bytearray()
    async for part in request.content.iter_chunked(65536):
        if len(buf) + len(part) > limit:
            raise web.HTTPRequestEntityTooLarge(max_size=limit, actual_size=len(buf) + len(part))
        buf.extend(part)
    return bytes(buf)


def blocks(manifest, booth, slot):
    if (not isinstance(manifest, dict) or type(manifest.get("version")) is not int
            or manifest["version"] not in (1, 2) or manifest.get("booth") != booth
            or manifest.get("mode") != slot or not isinstance(manifest.get("files"), list)):
        raise web.HTTPBadRequest()
    library = "library.zst" if manifest["version"] == 2 else "library.gz"
    result, paths = {}, set()
    for item in manifest["files"]:
        if not isinstance(item, dict):
            raise web.HTTPBadRequest()
        name, size, parts = (item.get(k) for k in ("target", "size", "parts"))
        if (not isinstance(name, str) or name.lower() in paths or type(size) is not int or size < 0
                or name != library and not name.startswith(("imports/", "bibles/", "myPlan-attachments/"))
                or name == library and not size
                or any(c in name for c in ("\\", ":", "\0"))
                or any(not part or part.endswith((".", " ")) for part in name.split("/"))
                or not isinstance(parts, list) or len(parts) != (size + BLOCK - 1) // BLOCK):
            raise web.HTTPBadRequest()
        paths.add(name.lower())
        for key in parts:
            if not isinstance(key, str) or not HASH.fullmatch(key):
                raise web.HTTPBadRequest()
            length = min(size, BLOCK)
            if result.setdefault(key, length) != length:
                raise web.HTTPBadRequest()
            size -= length
    if library not in paths or not result or slot == "data" and paths != {library}:
        raise web.HTTPBadRequest()
    return result


class Backups:
    def __init__(self, gateway, folder):
        self.g = gateway
        self.db = gateway.db
        self.root = Path(folder)
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS backup_owner (
              booth TEXT PRIMARY KEY REFERENCES booths(id), machine TEXT NOT NULL,
              nonce TEXT NOT NULL, lookup TEXT UNIQUE NOT NULL);
            CREATE TABLE IF NOT EXISTS backup_sets (
              booth TEXT NOT NULL, slot TEXT NOT NULL, revision TEXT NOT NULL,
              manifest BLOB NOT NULL, saved INTEGER NOT NULL, expires INTEGER NOT NULL,
              PRIMARY KEY(booth,slot));
            CREATE INDEX IF NOT EXISTS backup_state ON backup_sets(booth,slot,revision,saved,expires);
            CREATE TABLE IF NOT EXISTS backup_pending (
              booth TEXT NOT NULL, slot TEXT NOT NULL, manifest BLOB NOT NULL, PRIMARY KEY(booth,slot));
            CREATE TABLE IF NOT EXISTS backup_parts (
              booth TEXT NOT NULL, slot TEXT NOT NULL, hash TEXT NOT NULL, bytes INTEGER NOT NULL,
              PRIMARY KEY(booth,slot,hash));
            CREATE INDEX IF NOT EXISTS backup_refs ON backup_parts(booth,hash);
            CREATE TABLE IF NOT EXISTS backup_files (
              booth TEXT NOT NULL, hash TEXT NOT NULL, packed TEXT, PRIMARY KEY(booth,hash));
        """)
        if "packed" not in {r["name"] for r in self.db.execute("PRAGMA table_info(backup_files)")}:
            self.db.execute("ALTER TABLE backup_files ADD COLUMN packed TEXT")
        self.lock = asyncio.Lock()
        self.cleanup = set()

    def code(self, booth, nonce):
        # Reproducible by the authorised server. No readable recovery code in the database.
        return self.g.digest("recovery", booth, nonce)[:24].upper()

    def owner(self, booth, machine):
        nonce = secrets.token_hex(16)
        lookup = self.g.digest("restore", "", self.code(booth, nonce))
        self.db.execute("INSERT OR REPLACE INTO backup_owner VALUES (?,?,?,?)", (booth, machine, nonce, lookup))

    def sender(self, request, enroll=False):
        booth = request.headers.get("X-Booth", "")
        machine = request.headers.get("X-Machine", "")
        if not ID.fullmatch(booth) or not ID.fullmatch(machine):
            raise web.HTTPForbidden()
        row = self.g.booth(booth)
        if not row and enroll:
            agent = request.headers.get("Authorization", "").removeprefix("Bearer ")
            if not AGENT.fullmatch(agent) or not hmac.compare_digest(
                    request.headers.get("X-Booth-Enrollment", ""), self.g.enrollment):
                raise web.HTTPForbidden()
            self.db.execute("INSERT INTO booths VALUES (?, ?, '', '', 0, 0)",
                            (booth, self.g.digest("agent", booth, agent)))
            row = self.g.booth(booth)
        if not self.g.agent_ok(request, row):
            raise web.HTTPForbidden()
        owner = self.db.execute("SELECT machine FROM backup_owner WHERE booth=?", (booth,)).fetchone()
        if not owner and enroll:
            self.owner(booth, machine)
            self.db.commit()
        elif not owner or owner["machine"] != machine:
            raise web.HTTPForbidden()
        return booth

    def receiver(self, request):
        code = request.headers.get("Authorization", "").removeprefix("Recovery ").replace("-", "").upper()
        row = self.db.execute("SELECT booth FROM backup_owner WHERE lookup=?",
                              (self.g.digest("restore", "", code),)).fetchone()
        if not row:
            self.g.spend("restore:" + self.g.client(request)[1], 8, 300)
            raise web.HTTPUnauthorized()
        return row[0]

    def get(self, booth, slot, manifest=False):
        # Do not walk a multi-megabyte manifest's overflow pages per block.
        columns = "*" if manifest else "revision, saved, expires"
        index = "" if manifest else "INDEXED BY backup_state"
        return self.db.execute(f"SELECT {columns} FROM backup_sets {index} WHERE booth=? AND slot=? AND (expires=0 OR expires>?)",
                               (booth, slot, int(time.time()))).fetchone()

    def drop(self, booth, slot):
        self.db.execute("DELETE FROM backup_pending WHERE booth=? AND slot=?", (booth, slot))
        self.db.execute("DELETE FROM backup_sets WHERE booth=? AND slot=?", (booth, slot))
        self.db.execute("DELETE FROM backup_parts WHERE booth=? AND slot=?", (booth, slot))

    def collect(self, booth, after=""):
        # Release the gateway between batches when a large move expires.
        # Recheck references in each batch in case another upload has started.
        rows = self.db.execute("""SELECT hash FROM backup_files f WHERE booth=? AND hash>? AND NOT EXISTS
          (SELECT 1 FROM backup_parts p WHERE p.booth=f.booth AND p.hash=f.hash)
          ORDER BY hash LIMIT 128""", (booth, after)).fetchall()
        with self.db:
            for (key,) in rows:
                try:
                    (self.root / booth / key).unlink(missing_ok=True)
                except OSError:
                    self.cleanup.add(booth)
                    logging.exception("Backup cleanup failed for %s", booth)
                    return
                self.db.execute("DELETE FROM backup_files WHERE booth=? AND hash=?", (booth, key))
        if len(rows) == 128:
            asyncio.get_running_loop().call_soon(self.collect, booth, rows[-1][0])

    def expire(self):
        stale = self.db.execute("SELECT booth,slot FROM backup_sets WHERE expires>0 AND expires<=?",
                                (int(time.time()),)).fetchall()
        with self.db:
            for booth, slot in stale:
                self.drop(booth, slot)
        for booth in {r[0] for r in stale}:
            self.collect(booth)

    async def maintenance(self, app):
        async def run():
            # Finish any interrupted cleanup from the previous process.
            self.cleanup.update(r[0] for r in self.db.execute("SELECT DISTINCT booth FROM backup_files"))
            while True:
                pending, self.cleanup = self.cleanup, set()
                self.expire()
                for booth in pending:
                    self.collect(booth)
                    await asyncio.sleep(0)
                await asyncio.sleep(30)
        task = asyncio.create_task(run())
        yield
        task.cancel()
        with suppress(asyncio.CancelledError):
            await task

    async def status(self, request):
        booth = self.sender(request, True)
        owner = self.db.execute("SELECT nonce FROM backup_owner WHERE booth=?", (booth,)).fetchone()
        sets = {r["slot"]: dict(r) for r in self.db.execute(
            "SELECT slot,revision,saved,expires FROM backup_sets WHERE booth=? AND (expires=0 OR expires>?)",
            (booth, int(time.time())))}
        return reply(code=self.code(booth, owner[0]), handoff=self.g.digest("handoff", booth, owner[0]),
                     sets=sets, libraryVersion=2)

    async def stage(self, request):
        self.sender(request)
        raw = await read(request, 64 * 1024 * 1024)
        booth, slot = self.sender(request), request.match_info["slot"]
        sha = hashlib.sha256(raw).hexdigest()
        stage = "_" + slot
        previous = self.get(booth, stage)
        if previous and previous["revision"] == sha:
            # A restart with the same snapshot needs only its remaining keys.
            missing = [r[0] for r in self.db.execute("""SELECT p.hash FROM backup_parts p WHERE booth=? AND slot=?
                AND NOT EXISTS(SELECT 1 FROM backup_files f WHERE f.booth=p.booth AND f.hash=p.hash)""", (booth, stage))]
            return reply(missing=missing, revision=sha, packing=1)
        try:
            parts = await asyncio.to_thread(lambda: blocks(json.loads(raw), booth, slot))
        except (ValueError, RecursionError):
            raise web.HTTPBadRequest() from None
        self.sender(request)
        if slot == "move" and self.get(booth, slot):
            raise web.HTTPConflict(text="Move already available")
        self.root.mkdir(parents=True, exist_ok=True, mode=0o700)
        # Charge each pending block once, even when another slot needs the same
        # bytes. Reject before changing the previous resumable stage.
        known = {r[0] for r in self.db.execute("SELECT hash FROM backup_files WHERE booth=?", (booth,))}
        missing = [key for key in parts if key not in known]
        required = sum(parts[k] for k in missing)
        now = int(time.time())
        reserved = self.db.execute("""SELECT p.booth,p.hash,MAX(p.bytes) FROM backup_sets s
            JOIN backup_parts p ON s.booth=p.booth AND s.slot=p.slot
            WHERE s.slot IN ('_move','_event','_data') AND s.expires>?
            AND (s.booth!=? OR s.slot!=?)
            AND NOT EXISTS (SELECT 1 FROM backup_files f WHERE f.booth=p.booth AND f.hash=p.hash)
            GROUP BY p.booth,p.hash""", (now, booth, stage))
        required += sum(n for owner, k, n in reserved if owner != booth or k not in parts)
        if required + DISK_MARGIN > shutil.disk_usage(self.root).free:
            raise web.HTTPInsufficientStorage()
        with self.db:
            self.drop(booth, stage)
            # Renew the inactivity deadline without rewriting a multi-MiB
            # manifest on every PUT. Publish it only in the commit transaction.
            self.db.execute("INSERT INTO backup_sets VALUES (?,?,?,?,0,?)",
                            (booth, stage, sha, b"", now + STAGE_SECONDS))
            self.db.execute("INSERT INTO backup_pending VALUES (?,?,?)", (booth, stage, raw))
            # Insert in index order to keep SQLite page churn bounded.
            self.db.executemany("INSERT INTO backup_parts VALUES (?,?,?,?)",
                                ((booth, stage, k, parts[k]) for k in sorted(parts)))
        self.collect(booth)
        return reply(missing=missing, revision=sha, packing=1)

    async def put(self, request):
        self.sender(request)
        data = await read(request, BLOCK)
        key = request.match_info["key"]
        packed = request.headers.get("X-MP-Packed")
        if packed is not None and (not HASH.fullmatch(packed) or data[:1] not in (b"L", b"B")):
            raise web.HTTPBadRequest()
        if await asyncio.to_thread(lambda: hashlib.sha256(data).hexdigest()) != (packed or key):
            raise web.HTTPBadRequest()
        async with self.lock:
            booth = self.sender(request)
            stage = "_" + request.match_info["slot"]
            row = self.get(booth, stage)
            part = self.db.execute("SELECT bytes FROM backup_parts WHERE booth=? AND slot=? AND hash=?",
                                   (booth, stage, key)).fetchone()
            if not row or row["revision"] != request.headers.get("If-Match") or not part:
                raise web.HTTPConflict()
            if (packed and len(data) >= part[0]) or (not packed and len(data) != part[0]):
                raise web.HTTPBadRequest()
            folder = self.root / booth
            folder.mkdir(parents=True, exist_ok=True, mode=0o700)
            if self.db.execute("SELECT 1 FROM backup_files WHERE booth=? AND hash=?", (booth, key)).fetchone():
                return reply(ok=True)
            if shutil.disk_usage(folder).free < DISK_MARGIN + len(data):
                raise web.HTTPInsufficientStorage()
            tmp = folder / (key + ".part")
            try:
                await asyncio.to_thread(store_block, tmp, data)
                self.sender(request)
                current = self.get(booth, stage)
                if not current or current["revision"] != row["revision"]:
                    raise web.HTTPConflict()
                os.replace(tmp, folder / key)
            except OSError as exc:
                if exc.errno in (errno.ENOSPC, errno.EDQUOT):
                    raise web.HTTPInsufficientStorage() from exc
                raise
            finally:
                tmp.unlink(missing_ok=True)
            self.db.execute("INSERT INTO backup_files(booth,hash,packed) VALUES (?,?,?)", (booth, key, packed))
            self.db.execute("UPDATE backup_sets SET expires=? WHERE booth=? AND slot=?",
                            (int(time.time()) + STAGE_SECONDS, booth, stage))
            self.db.commit()
        return reply(ok=True)

    async def commit(self, request):
        booth, slot = self.sender(request), request.match_info["slot"]
        stage = "_" + slot
        row = self.get(booth, stage)
        current = self.get(booth, slot)
        if current and current["revision"] == request.headers.get("If-Match"):
            return reply(saved=current["saved"], expires=current["expires"])
        if not row or row["revision"] != request.headers.get("If-Match") or slot == "move" and current:
            raise web.HTTPConflict()
        if self.db.execute("""SELECT 1 FROM backup_parts p WHERE booth=? AND slot=?
            AND NOT EXISTS(SELECT 1 FROM backup_files f WHERE f.booth=p.booth AND f.hash=p.hash) LIMIT 1""",
                           (booth, stage)).fetchone():
            raise web.HTTPConflict(text="Missing files")
        now = int(time.time())
        expires = now + MOVE_SECONDS if slot == "move" else 0
        with self.db:
            self.drop(booth, slot)
            self.db.execute("""UPDATE backup_sets SET slot=?, saved=?, expires=?,
                manifest=COALESCE((SELECT manifest FROM backup_pending WHERE booth=? AND slot=?),manifest)
                WHERE booth=? AND slot=?""", (slot, now, expires, booth, stage, booth, stage))
            self.db.execute("DELETE FROM backup_pending WHERE booth=? AND slot=?", (booth, stage))
            self.db.execute("UPDATE backup_parts SET slot=? WHERE booth=? AND slot=?", (slot, booth, stage))
        self.collect(booth)
        return reply(saved=now, expires=expires)

    async def fetch(self, request):
        if request.method == "HEAD" and "X-Booth" in request.headers:
            booth = self.sender(request)
            stage = "_" + request.match_info["slot"]
            row = self.get(booth, stage)
            if not row or row["revision"] != request.headers.get("If-Match"):
                raise web.HTTPConflict()
            stored = self.db.execute("""SELECT 1 FROM backup_parts JOIN backup_files USING (booth,hash)
                WHERE booth=? AND slot=? AND hash=?""", (booth, stage, request.match_info.get("key"))).fetchone()
            return web.Response(status=204 if stored else 200, headers=PRIVATE)
        booth = self.receiver(request)
        slot = request.match_info["slot"]
        row = self.get(booth, slot, "key" not in request.match_info)
        if not row:
            raise web.HTTPNotFound()
        key = request.match_info.get("key")
        if not key:
            return web.Response(body=row["manifest"], content_type="application/json",
                                headers=PRIVATE | {"X-MP-Expires": str(row["expires"])})
        part = self.db.execute("""SELECT packed FROM backup_parts JOIN backup_files USING (booth,hash)
            WHERE booth=? AND slot=? AND hash=?""", (booth, slot, key)).fetchone()
        if row["revision"] != request.headers.get("If-Match") or not part:
            raise web.HTTPConflict()
        headers = PRIVATE
        if part["packed"]:
            if request.headers.get("X-MP-Packing") != "1":
                raise web.HTTPNotAcceptable()
            headers = PRIVATE | {"X-MP-Packed": part["packed"]}
        data = await asyncio.to_thread((self.root / booth / key).read_bytes)
        return web.Response(body=data, headers=headers)

    async def claim(self, request):
        # Called only after the destination verifies and stages the entire snapshot.
        booth = self.receiver(request)
        slot = request.match_info["slot"]
        row = self.get(booth, slot)
        if not row or row["revision"] != request.headers.get("If-Match"):
            raise web.HTTPConflict()
        return await self.transfer(request, booth)

    async def adopt(self, request):
        # A LAN or disk transfer can finish offline. Use its one-time ticket when back online.
        booth = request.headers.get("X-Booth", "")
        row = self.db.execute("SELECT nonce FROM backup_owner WHERE booth=?", (booth,)).fetchone()
        ticket = request.headers.get("X-Handoff", "")
        if not row or not HASH.fullmatch(ticket) or not hmac.compare_digest(
                ticket, self.g.digest("handoff", booth, row["nonce"])):
            raise web.HTTPForbidden()
        return await self.transfer(request, booth)

    async def transfer(self, request, booth):
        machine, token = request.headers.get("X-Machine", ""), request.headers.get("X-New-Agent", "")
        if not ID.fullmatch(machine) or not AGENT.fullmatch(token):
            raise web.HTTPBadRequest()
        with self.db:
            self.owner(booth, machine)
            self.db.execute("UPDATE booths SET token=?,enabled=0,passcode='' WHERE id=?",
                            (self.g.digest("agent", booth, token), booth))
            for old in ("move", "_move", "_event", "_data"):
                self.drop(booth, old)
        self.collect(booth)
        socket = self.g.controls.get(booth)
        if socket is not None:
            await socket.close()
        await self.g.revoke_booth(booth)
        return reply(ok=True)

    async def admin(self, request):
        self.plan.check(request)
        actor = (await self.plan.superadmin(self.plan.admin_token(request)))["id"]
        if "id" not in request.match_info:
            rows = self.db.execute("""SELECT b.id,b.name FROM booths b JOIN backup_owner o ON b.id=o.booth
                                      ORDER BY b.name,b.id""")
            return reply(booths=[dict(b) for b in rows])
        booth = request.match_info["id"]
        row = self.db.execute("SELECT nonce FROM backup_owner WHERE booth=?", (booth,)).fetchone()
        if not row:
            raise web.HTTPNotFound()
        logging.info("Backup code retrieved by superadmin %s for %s", actor, booth)
        return reply(code=self.code(booth, row[0]))

    def routes(self, app, plan):
        base = "/agent/backup/"
        slot = base + "{slot:data|event|move}"
        key = "/{key:[0-9a-f]{64}}"
        app.router.add_post(base + "status", self.status)
        app.router.add_post(base + "adopt", self.adopt)
        app.router.add_post(slot + "/stage", self.stage)
        app.router.add_put(slot + key, self.put)
        app.router.add_post(slot + "/commit", self.commit)
        app.router.add_get(slot, self.fetch)
        app.router.add_get(slot + key, self.fetch)
        app.router.add_post(slot + "/claim", self.claim)
        if plan:
            self.plan = plan
            app.router.add_get("/plan/api/admin/recovery", self.admin)
            app.router.add_post("/plan/api/admin/recovery/{id}", self.admin)
        app.cleanup_ctx.append(self.maintenance)
