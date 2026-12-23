"""Outbound booth relay for myPresenter Web and device pairing for myPlan."""

import argparse
import asyncio
import hashlib
import hmac
import ipaddress
import os
import re
import secrets
import sqlite3
import sys
import time
import weakref
from contextlib import suppress
from dataclasses import dataclass, field
from pathlib import Path
from urllib.parse import urlsplit

from slide_remote import SlideRemote
from laptop import Laptop
from backup import Backups

from aiohttp import ClientError, ClientSession, ClientTimeout, WSCloseCode, WSMsgType, web

# Keep the faster loop local to the Linux relay. Other clients can import Gateway with asyncio.
if sys.platform == "linux":
    from uvloop import new_event_loop
else:
    from asyncio import new_event_loop

ID = re.compile(r"[A-Z0-9]{12,24}\Z")
CODE = re.compile(r"[0-9]{6,12}\Z")
SHORT_ID = re.compile(r"[A-Z0-9]{6}")
PIN = re.compile(r"[0-9]{4}")
TOKEN = re.compile(r"[A-Za-z0-9_-]{32,128}\Z")
# The shape of api::new_token() on the desktop. Format is not authentication.
DESKTOP_ID = re.compile(r"[A-HJ-NP-Z2-9]{20}")
DESKTOP_AGENT = re.compile(r"Bearer ([A-HJ-NP-Z2-9]{60})")
PROFILE_TIMEOUT = 30
MAX_FRAME = 16 * 1024 * 1024
SESSION_SECONDS = 30 * 86400
AUDIT_SECONDS = 30 * 86400
COOKIE = "mypresenter_access"


@dataclass
class WaitingBooth:
    """A fresh install may offer a profile, but has no permissions until myPlan pairs it."""
    socket: web.WebSocketResponse
    peer: str
    agent_hash: str
    seen: float
    name: str = ""
    code_hash: str = ""
    alias: str = ""
    pin_hash: str = ""
    capabilities: dict = field(default_factory=dict)
    window: int = 0
    frames: int = 0

    def accepts(self, now):
        # The desktop sends its profile every ten seconds. Other events
        # must not keep an abandoned registration alive.
        if int(now) != self.window:
            self.window, self.frames = int(now), 0
        self.frames += 1
        return self.frames <= 128 and now - self.seen < PROFILE_TIMEOUT


@dataclass
class Grant:
    booth: str
    expires: int
    device: str
    ip: str
    location: str
    active: web.WebSocketResponse | None = None
    agent: asyncio.Future | None = None
    target: web.WebSocketResponse | None = None
    tunnel: str = ""
    finished: asyncio.Event | None = None
    plan: bool = False
    requested_control: bool = False
    operating: bool = False
    control_epoch: int | None = None
    claim_until: float = 0.0


def clean(value, limit):
    return " ".join(str(value or "").split())[:limit]


def plan_defaults(snapshot):
    # Proto3 omits empty strings and repeated fields. The PIC editor needs
    # a stable document shape even before the operator adds a first section.
    for source in snapshot.get("presentations", []):
        source.setdefault("name", "")
    for collection in ("templates", "rundowns"):
        for doc in snapshot.get(collection, []):
            doc.setdefault("name", "")
            for segment in doc.setdefault("segments", []):
                segment.setdefault("name", "")
                for item in segment.get("items", []):
                    if "presentation" in item:
                        item["presentation"].setdefault("name", "")


async def object_body(request):
    try:
        data = await request.json()
    except (ValueError, TypeError):
        raise web.HTTPBadRequest() from None
    if not isinstance(data, dict):
        raise web.HTTPBadRequest()
    return data


def device_name(ua):
    platform = next((name for token, name in [
        ("Android", "Android"), ("iPhone", "iPhone"), ("iPad", "iPad"),
        ("Windows", "Windows"), ("Macintosh", "macOS"), ("Linux", "Linux"),
    ] if token in ua), "")
    browser = next((name for token, name in [
        ("Edg/", "Edge"), ("OPR/", "Opera"), ("Firefox/", "Firefox"),
        ("Chrome/", "Chrome"), ("CriOS/", "Chrome"), ("Safari/", "Safari"),
    ] if token in ua), "Browser")
    return " · ".join(x for x in (browser, platform) if x)


class Gateway:
    def __init__(self, db_path, key, enrollment, web_origin, plan_key=None, trusted_proxy=None, lyrics_core=None):
        if len(key) < 32 or len(enrollment) < 32 or plan_key is not None and len(plan_key) < 32:
            raise ValueError("Gateway secrets must contain at least 32 characters")
        self.key = key.encode()
        self.enrollment = enrollment
        self.plan_key = plan_key
        self.origin = web_origin.rstrip("/")
        self.trusted_proxy = trusted_proxy
        if lyrics_core and not re.fullmatch(r"ws://127\.0\.0\.1:[0-9]{1,5}(?:/api)?", lyrics_core):
            raise ValueError("The myPlan lyric core must listen on local loopback")
        self.lyrics_core = lyrics_core
        self.lyric_slots = asyncio.Semaphore(2)
        self.plan_assets = None
        self.plan_file_booths = set()
        self.plan_features = {}
        self.control_booths = {}
        self.plan_watchers = {}
        self.stopping = False
        self.sockets = weakref.WeakSet()
        self.plan_notifications = False
        self.plan = None
        self.db = sqlite3.connect(db_path)
        self.db.row_factory = sqlite3.Row
        self.remote = SlideRemote(self)
        self.laptop = Laptop(self)
        self.db.executescript("""
            PRAGMA journal_mode=WAL;
            PRAGMA foreign_keys=ON;
            CREATE TABLE IF NOT EXISTS booths (
              id TEXT PRIMARY KEY, token TEXT NOT NULL, passcode TEXT NOT NULL,
              name TEXT NOT NULL, enabled INTEGER NOT NULL, last_online INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS booth_frame_rates (
              booth TEXT PRIMARY KEY REFERENCES booths(id) ON DELETE CASCADE, rate TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS laptop_codes (
              booth TEXT PRIMARY KEY REFERENCES booths(id) ON DELETE CASCADE, code TEXT UNIQUE NOT NULL);
            CREATE TABLE IF NOT EXISTS booth_codes (
              booth TEXT PRIMARY KEY REFERENCES booths(id) ON DELETE CASCADE,
              alias TEXT UNIQUE NOT NULL, pin TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS audit (
              booth TEXT NOT NULL REFERENCES booths(id), time INTEGER NOT NULL,
              source TEXT NOT NULL, device TEXT NOT NULL, ip TEXT NOT NULL, location TEXT NOT NULL);
            CREATE INDEX IF NOT EXISTS audit_booth_time ON audit(booth, time);
            CREATE TABLE IF NOT EXISTS pairings (
              account TEXT NOT NULL, booth TEXT NOT NULL REFERENCES booths(id), alias TEXT NOT NULL DEFAULT '',
              PRIMARY KEY(account, booth));
            CREATE TABLE IF NOT EXISTS limits (
              scope TEXT PRIMARY KEY, hits INTEGER NOT NULL, expires INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS browser_sessions (
              key TEXT PRIMARY KEY, booth TEXT NOT NULL REFERENCES booths(id) ON DELETE CASCADE,
              expires INTEGER NOT NULL, control_epoch TEXT, transferred INTEGER NOT NULL DEFAULT 0);
            CREATE INDEX IF NOT EXISTS browser_sessions_booth ON browser_sessions(booth, expires);
            CREATE INDEX IF NOT EXISTS browser_sessions_expiry ON browser_sessions(expires);
        """)
        if "device" not in {r["name"] for r in self.db.execute("PRAGMA table_info(browser_sessions)")}:
            self.db.execute("ALTER TABLE browser_sessions ADD COLUMN device TEXT NOT NULL DEFAULT ''")
        self.controls = {}
        self.connecting = set()
        self.waiting = {}
        self.grants = {}
        self.tunnels = {}
        self.plan_busy = set()
        self.plan_locks = {}
        self.plan_waiters = {}
        self.last_cleanup = 0

    def digest(self, kind, booth, value):
        return hmac.new(self.key, f"{kind}\0{booth}\0{value}".encode(), hashlib.sha256).hexdigest()

    def booth(self, access_id):
        return self.db.execute("SELECT * FROM booths WHERE id = ?", (access_id,)).fetchone()

    def candidate_id(self, booth, attempt):
        # A reconnect before first pairing must not invalidate the ID on screen.
        bits = bytes.fromhex(self.digest("booth-alias", booth, str(attempt)))
        return "".join("ABCDEFGHJKLMNPQRSTUVWXYZ23456789"[n & 31] for n in bits[:6])

    def short_id(self, booth):
        # Keep the permanent ID for backups, grants, links and queued work.
        row = self.db.execute("SELECT alias FROM booth_codes WHERE booth=?", (booth,)).fetchone()
        if row:
            return row["alias"]
        attempt = 0
        while True:
            alias = self.candidate_id(booth, attempt)
            attempt += 1
            if not any(c.isdigit() for c in alias) or not any(c.isalpha() for c in alias):
                continue
            if not any(w.alias == alias for w in self.waiting.values()) and not self.db.execute(
                "SELECT 1 FROM booth_codes WHERE alias=?", (alias,)
            ).fetchone():
                return alias

    def store_code(self, booth, alias, pin):
        if alias:
            self.db.execute("""INSERT INTO booth_codes VALUES (?,?,?)
                ON CONFLICT(booth) DO UPDATE SET pin=excluded.pin WHERE pin<>excluded.pin""", (booth, alias, pin))
        else:
            self.db.execute("UPDATE booth_codes SET pin='' WHERE booth=? AND pin<>''", (booth,))

    def client(self, request):
        peer = request.remote or ""
        addr, location = peer, ""
        if self.trusted_proxy and peer == self.trusted_proxy:
            with suppress(ValueError):
                addr = str(ipaddress.ip_address(request.headers.get("X-Real-IP", "")))
                location = ", ".join(filter(None, (
                    clean(request.headers.get("X-Geo-City"), 64),
                    clean(request.headers.get("X-Geo-Country"), 32),
                )))
        return device_name(request.headers.get("User-Agent", "")), addr, location

    def check_origin(self, request):
        if request.headers.get("Origin") != self.origin:
            raise web.HTTPForbidden()

    def spend(self, scope, cap, seconds):
        now = int(time.time())
        row = self.db.execute("SELECT hits, expires FROM limits WHERE scope = ?", (scope,)).fetchone()
        if row and row["expires"] > now:
            if row["hits"] >= cap:
                raise web.HTTPTooManyRequests(headers={"Retry-After": str(row["expires"] - now)})
            self.db.execute("UPDATE limits SET hits = hits + 1 WHERE scope = ?", (scope,))
        else:
            self.db.execute("INSERT OR REPLACE INTO limits VALUES (?, 1, ?)", (scope, now + seconds))
        self.db.commit()

    def record(self, booth, source, client):
        self.db.execute("INSERT INTO audit VALUES (?, ?, ?, ?, ?, ?)", (booth, int(time.time()), source, *client))
        self.db.commit()

    def rows(self, booth):
        return [dict(row) for row in self.db.execute(
            "SELECT time, source, device, ip, location FROM audit WHERE booth = ? AND time >= ? "
            "ORDER BY time DESC, rowid DESC LIMIT 80", (booth, int(time.time()) - AUDIT_SECONDS),
        )]

    def websocket(self, *, heartbeat, max_msg_size):
        ws = web.WebSocketResponse(heartbeat=heartbeat, max_msg_size=max_msg_size)
        self.sockets.add(ws)
        return ws

    async def shutdown(self, _):
        # A restart ends live connections, not the browser or PIC sessions.
        self.stopping = True
        for booth in self.plan_watchers:
            self.plans_changed(booth)
        # Slow peers must not use the service's entire stop window.
        with suppress(TimeoutError):
            async with asyncio.timeout(2):
                await asyncio.gather(*(
                    ws.close(code=WSCloseCode.SERVICE_RESTART, message=b"Service restart")
                    for ws in self.sockets if ws.prepared and not ws.closed
                ))

    def plans_changed(self, booth):
        if self.plan:
            self.plan.file_sync.changed(booth)
        for waiter in self.plan_watchers.get(booth, ()):
            waiter.set()

    async def cleanup(self):
        now = int(time.time())
        if now - self.last_cleanup >= 60:
            self.last_cleanup = now
            self.db.execute("DELETE FROM audit WHERE time < ?", (now - AUDIT_SECONDS,))
            self.db.execute("DELETE FROM limits WHERE expires <= ?", (now,))
            self.db.execute("DELETE FROM browser_sessions WHERE expires <= ?", (now,))
            self.db.commit()
        for token, grant in list(self.grants.items()):
            if grant.expires <= now:
                await self.revoke(token)

    async def revoke(self, token, *, forget=True):
        grant = self.grants.pop(token, None)
        if forget and token and (not grant or not grant.plan):
            self.db.execute("DELETE FROM browser_sessions WHERE key=?", (token,))
            self.db.commit()
        if not grant:
            return
        if grant.agent and not grant.agent.done():
            grant.agent.cancel()
        self.tunnels.pop(grant.tunnel, None)
        for ws in (grant.active, grant.target):
            if ws is not None and ws.prepared and not ws.closed:
                await ws.close(code=1008 if forget else 1012, message=b"Access ended" if forget else b"Booth offline")

    async def revoke_booth(self, booth, *, forget=True):
        self.remote.end(booth, forget=True)
        if forget:
            self.db.execute("DELETE FROM browser_sessions WHERE booth=?", (booth,))
            self.db.commit()
        for token, grant in list(self.grants.items()):
            if grant.booth == booth:
                await self.revoke(token, forget=forget)

    def browsers(self, booth):
        for row in self.db.execute("SELECT key,device,expires FROM browser_sessions WHERE booth=? AND expires>?",
                                   (booth, int(time.time()))):
            yield row["key"], {"id": self.digest("device", booth, row["key"])[:32],
                              "device": row["device"] or "Browser", "source": "mypresenter_web",
                              "name": "", "time": row["expires"] - SESSION_SECONDS}

    def devices(self, booth):
        devices = [d for _, d in self.browsers(booth)]
        if self.plan:
            devices.extend(self.plan.devices(booth))
        return sorted(devices, key=lambda d: d["time"], reverse=True)

    async def disconnect(self, request):
        booth = request.match_info["id"]
        row = self.booth(booth)
        if ("Origin" in request.headers or not self.agent_ok(request, row)
                or not row["enabled"] or booth not in self.controls or self.controls[booth].closed):
            raise web.HTTPForbidden()
        device = request.match_info["device"]
        key = next((k for k, d in self.browsers(booth) if d["id"] == device), None)
        if key:
            await self.revoke(key)
        elif not self.plan or not self.plan.disconnect(booth, device):
            raise web.HTTPNotFound()
        return web.Response(status=204, headers={"Cache-Control": "no-store"})

    def browser_key(self, request):
        cookie = request.cookies.get(COOKIE, "")
        return self.digest("browser", "", cookie) if TOKEN.fullmatch(cookie) else ""

    def browser_grant(self, request):
        """Rebuild only the authenticated browser grant. A new tunnel must still claim control."""
        key = self.browser_key(request)
        if not key:
            return None
        grant = self.grants.get(key)
        if grant is not None:
            return grant if not grant.plan and grant.expires > time.time() else None
        row = self.db.execute("""
            SELECT s.* FROM browser_sessions s JOIN booths b ON b.id=s.booth
            WHERE s.key=? AND s.expires>? AND b.enabled=1
        """, (key, int(time.time()))).fetchone()
        if not row:
            return None
        # Epoch is an unsigned 64-bit identifier, stored as decimal text in SQLite.
        epoch = int(row["control_epoch"]) if row["control_epoch"] is not None else None
        grant = Grant(row["booth"], row["expires"], *self.client(request),
                      requested_control=epoch is not None, control_epoch=epoch)
        self.grants[key] = grant
        return grant

    async def resume(self, request):
        self.check_origin(request)
        await self.cleanup()
        grant = self.browser_grant(request)
        result = {"authenticated": grant is not None}
        if grant:
            row = self.db.execute("SELECT transferred FROM browser_sessions WHERE key=?",
                                  (self.browser_key(request),)).fetchone()
            result["transferred"] = bool(row and row["transferred"])
        return web.json_response(result, headers={"Cache-Control": "no-store"})

    async def logout(self, request):
        self.check_origin(request)
        await self.revoke(self.browser_key(request))
        response = web.Response(status=204, headers={"Cache-Control": "no-store"})
        response.del_cookie(COOKIE, path="/access/")
        return response

    def remember_control(self, key, booth, epoch):
        if epoch is not None:
            # Supersede even a disconnected browser. Refresh must never steal the show back.
            self.db.execute("""UPDATE browser_sessions SET control_epoch=NULL, transferred=1
                               WHERE booth=? AND key<>? AND control_epoch IS NOT NULL""", (booth, key))
            for other_key, other in self.grants.items():
                if other_key != key and other.booth == booth and not other.plan:
                    other.requested_control = False
                    other.operating = False
        self.db.execute("UPDATE browser_sessions SET control_epoch=?, transferred=0 WHERE key=?",
                        (str(epoch) if epoch is not None else None, key))
        self.db.commit()

    async def verify(self, request, account=None, client=None, data=None):
        await self.cleanup()
        client = client or (self.client(request) if account is None else self.plan_client(request))
        scope = f"ip:{client[1]}" if account is None else f"plan:{account}"
        self.spend(scope, 30, 600)
        if data is None:
            data = await object_body(request)
        if account and request.path == "/plan/api/booths":
            # The PIC may have signed out while the request body was in flight.
            if not self.plan or self.plan.account(self.plan.identity(request)) != account:
                raise web.HTTPUnauthorized()
        access_id = str(data.get("accessId", "")).strip().replace("-", "").upper()
        code = data.get("passcode", "")
        if not isinstance(code, str):
            raise web.HTTPUnauthorized()
        short = bool(SHORT_ID.fullmatch(access_id))
        if short:
            if not PIN.fullmatch(code):
                raise web.HTTPUnauthorized()
            alias = access_id
            row = self.db.execute("SELECT booth,pin FROM booth_codes WHERE alias=?", (alias,)).fetchone()
            access_id = row["booth"] if row else next(
                (key for key, w in self.waiting.items() if w.alias == alias), "")
        elif not ID.fullmatch(access_id) or not CODE.fullmatch(code):
            raise web.HTTPUnauthorized()
        booth = self.booth(access_id)
        # Only MyPlan.booths, after identity() verified the signed-in PIC. Neither
        # browser login nor the internal service endpoint can enroll a device.
        waiting = None
        if not booth and account and request.path == "/plan/api/booths":
            waiting = self.waiting.get(access_id)
        if waiting:
            if not waiting.code_hash or waiting.socket.closed or time.monotonic() - waiting.seen >= PROFILE_TIMEOUT:
                raise web.HTTPUnauthorized()
            expected = waiting.pin_hash if short else waiting.code_hash
        elif booth and booth["enabled"]:
            expected = row["pin"] if short else booth["passcode"]
        else:
            raise web.HTTPUnauthorized()
        if short:
            # A new IP, a second PIC or reconnecting the booth cannot reset the budget.
            self.spend(f"pin:{access_id}", 5, 900)
            self.spend(f"pin-day:{access_id}", 15, 86400)
        else:
            self.spend(f"booth:{access_id}", 6, 300)
        if not hmac.compare_digest(expected, self.digest("code", access_id, code)):
            raise web.HTTPUnauthorized()
        if waiting:
            self.spend(f"enroll:{account}", 10, 3600)
            # No await from verification to binding the exact live socket. The
            # first pairing and device identity commit together. Never replace a key.
            with self.db:
                self.db.execute("INSERT INTO booths VALUES (?,?,?,?,1,?)",
                                (access_id, waiting.agent_hash, waiting.code_hash, waiting.name, int(time.time())))
                self.store_code(access_id, waiting.alias, waiting.pin_hash)
                self.db.execute("INSERT INTO pairings(account,booth) VALUES (?,?)", (account, access_id))
                self.store_rate(access_id, waiting.capabilities)
            del self.waiting[access_id]
            self.online(access_id, waiting.socket, True, waiting.capabilities)
            self.plans_changed(access_id)
            booth = self.booth(access_id)
        self.db.execute("DELETE FROM limits WHERE scope IN (?,?,?)",
                        (f"booth:{access_id}", f"pin:{access_id}", f"pin-day:{access_id}"))
        self.db.commit()
        if access_id not in self.controls:
            raise web.HTTPServiceUnavailable()
        return booth, client

    async def session(self, request):
        self.check_origin(request)
        await self.cleanup()
        data = await object_body(request)
        booth, client = await self.verify(request, data=data)
        previous = self.browser_key(request)
        if previous:
            await self.revoke(previous)
        sessions = self.db.execute("SELECT key FROM browser_sessions WHERE booth=? ORDER BY expires, rowid",
                                   (booth["id"],)).fetchall()
        if len(sessions) >= 8:
            now = time.monotonic()
            oldest = next((row["key"] for row in sessions if (g := self.grants.get(row["key"])) is None
                           or (g.active is None and g.claim_until <= now)), None)
            if not oldest:
                raise web.HTTPTooManyRequests(headers={"Retry-After": "60"})
            await self.revoke(oldest)
        token = secrets.token_urlsafe(32)
        key = self.digest("browser", "", token)
        epoch = self.control_booths.get(booth["id"])
        requested = epoch is not None and not self.control_claimed(booth["id"], epoch)
        expires = int(time.time()) + SESSION_SECONDS
        self.grants[key] = Grant(booth["id"], expires, *client, requested_control=requested,
                                 control_epoch=epoch, claim_until=time.monotonic() + 12 if requested else 0)
        self.db.execute("INSERT INTO browser_sessions(key,booth,expires,device) VALUES (?,?,?,?)",
                        (key, booth["id"], expires, client[0]))
        self.remember_control(key, booth["id"], epoch if requested else None)
        response = web.Response(status=204, headers={"Cache-Control": "no-store"})
        response.set_cookie(COOKIE, token, max_age=SESSION_SECONDS, path="/access/", httponly=True,
                            secure=self.origin.startswith("https://"), samesite="Strict")
        return response

    def has_operator(self, booth):
        return any(grant.booth == booth and grant.operating for grant in self.grants.values())

    def control_claimed(self, booth, epoch, *, except_grant=None):
        now = time.monotonic()
        return any(g is not except_grant and g.booth == booth and g.requested_control and g.control_epoch == epoch
                   and (g.operating or g.claim_until > now) for g in self.grants.values())

    async def handover(self, request):
        self.check_origin(request)
        grant = self.grants.get(self.browser_key(request))
        if not grant or grant.plan or grant.expires <= time.time():
            raise web.HTTPUnauthorized()
        data = await object_body(request)
        take = data.get("take")
        if type(take) is not bool:
            raise web.HTTPBadRequest()
        if not grant.active or grant.active.closed:
            raise web.HTTPConflict()
        self.spend(f"control:{grant.booth}:{grant.ip}", 16, 30)
        epoch = self.control_booths.get(grant.booth)
        if epoch is None:
            raise web.HTTPForbidden()
        if take == grant.operating:
            return web.json_response({"controlling": take}, headers={"Cache-Control": "no-store"})
        displaced = []
        if take:
            for other in self.grants.values():
                if other is grant or other.plan or other.booth != grant.booth or not other.requested_control:
                    continue
                if other.active and not other.active.closed:
                    displaced.append(other.active.close(code=4003, message=b"Control transferred"))
        self.remember_control(self.browser_key(request), grant.booth, epoch if take else None)
        grant.requested_control = take
        grant.operating = False
        grant.control_epoch = epoch
        grant.claim_until = time.monotonic() + 12
        # The newest valid request sets ownership before any connection is closed.
        # Reconnection always checks the latest reservation.
        if displaced:
            await asyncio.gather(*displaced, return_exceptions=True)
        if grant.active and not grant.active.closed:
            await grant.active.close(code=4004, message=b"Control changed")
        return web.json_response({"controlling": take}, headers={"Cache-Control": "no-store"})

    def web_control_booth(self, request):
        self.check_origin(request)
        grant = self.grants.get(self.browser_key(request))
        if not grant or grant.plan or grant.expires <= time.time():
            raise web.HTTPUnauthorized()
        if (not grant.operating or grant.control_epoch is None
                or not grant.active or grant.active.closed or not grant.target or grant.target.closed
                or self.control_booths.get(grant.booth) != grant.control_epoch):
            raise web.HTTPForbidden()
        return grant.booth

    def web_upload_identity(self, request):
        booth = self.web_control_booth(request)
        document, item = (request.match_info[key] for key in ("doc", "item"))
        if not all(value and len(value) <= 96 for value in (document, item)):
            raise web.HTTPNotFound()
        return f"web:{booth}", {"online": True}, (booth, document, item)

    async def web_upload(self, request):
        _, _, (booth, _, _) = self.web_upload_identity(request)
        if (not self.plan_assets or booth not in self.plan_file_booths
                or self.origin.startswith("https:") and not self.plan_assets.scanner):
            raise web.HTTPServiceUnavailable()
        return await self.plan_assets.save_upload(request, self.web_upload_identity, "mypresenter_web_control")

    async def web_media(self, request):
        """A picture or video for the booth's library. The booth fetches it with ImportMedia.upload."""
        booth = self.web_control_booth(request)
        if (not self.plan_assets or booth not in self.plan_file_booths
                or self.origin.startswith("https:") and not self.plan_assets.scanner):
            raise web.HTTPServiceUnavailable()
        return await self.plan_assets.stage_library_media(request, booth, lambda: self.web_control_booth(request))

    def agent_ok(self, request, booth):
        token = request.headers.get("Authorization", "").removeprefix("Bearer ")
        return bool(booth and TOKEN.fullmatch(token) and hmac.compare_digest(booth["token"], self.digest("agent", booth["id"], token)))

    def store_rate(self, access_id, data):
        rate = data.get("frameRate")
        if rate in ("29.97", "30", "59.94", "60"):
            # myPlan can prepare a deck while this booth is offline.
            self.db.execute("""INSERT INTO booth_frame_rates VALUES (?, ?)
                ON CONFLICT(booth) DO UPDATE SET rate=excluded.rate WHERE rate<>excluded.rate""",
                (access_id, rate))

    def online(self, access_id, ws, enabled, data):
        self.controls[access_id] = ws
        if enabled and self.remote.speakers:
            self.remote.speakers.set_live(access_id, data.get("liveRundown"))
        epoch = data.get("controlEpoch")
        if enabled and data.get("browserControl") is True and type(epoch) is int and 0 <= epoch < 2**64:
            self.control_booths[access_id] = epoch
        else:
            self.control_booths.pop(access_id, None)
        if data.get("planFiles") is True:
            self.plan_file_booths.add(access_id)
        else:
            self.plan_file_booths.discard(access_id)
        features = data.get("planFeatures")
        self.plan_features[access_id] = frozenset(
            name for name in ("scripture", "librarySearch", "rundownFiles", "fileRemoval", "pptx", "slidePreview", "cardPreview", "canva", "canvaPackages", "planMaterials", "planSync", "lyricEdits", "lyricPreview", "lyricStructure", "lyricMerge", "lyricDelete", "laptop")
            if isinstance(features, list) and name in features
        )

    async def control(self, request):
        access_id = request.match_info["id"]
        if not ID.fullmatch(access_id):
            raise web.HTTPForbidden()
        booth = self.booth(access_id)
        enrollment = request.headers.get("X-Booth-Enrollment", "")
        peer = None
        if booth is None and not enrollment and self.plan_notifications:
            agent = DESKTOP_AGENT.fullmatch(request.headers.get("Authorization", ""))
            if not DESKTOP_ID.fullmatch(access_id) or not agent or "Origin" in request.headers:
                raise web.HTTPForbidden()
            peer = self.client(request)[1]
            if len(self.waiting) >= 256 or sum(w.peer == peer for w in self.waiting.values()) >= 8:
                raise web.HTTPTooManyRequests()
            self.spend(f"waiting:{peer}", 60, 60)
            agent_hash = self.digest("agent", access_id, agent[1])
        elif booth is None:
            agent = request.headers.get("Authorization", "").removeprefix("Bearer ")
            if not enrollment.isascii() or not hmac.compare_digest(enrollment, self.enrollment) or not TOKEN.fullmatch(agent):
                raise web.HTTPForbidden()
            if access_id in self.connecting:
                raise web.HTTPConflict()
            self.db.execute("INSERT INTO booths VALUES (?, ?, '', '', 0, 0)", (access_id, self.digest("agent", access_id, agent)))
            self.db.commit()
        elif not self.agent_ok(request, booth):
            raise web.HTTPForbidden()
        if access_id in self.connecting or access_id in self.controls:
            raise web.HTTPConflict()
        self.connecting.add(access_id)
        # SDP answers for a guest laptop. First pairing keeps this socket, so a waiting booth gets the same size.
        ws = self.websocket(heartbeat=10, max_msg_size=16 * 1024)
        if peer is not None:
            self.waiting[access_id] = WaitingBooth(ws, peer, agent_hash, time.monotonic())
        try:
            await ws.prepare(request)
            while True:
                try:
                    msg = await ws.receive(timeout=PROFILE_TIMEOUT if access_id in self.waiting else None)
                except TimeoutError:
                    break
                if (msg.type == WSMsgType.CLOSE and msg.data == 1000 and msg.extra == "booth shutdown"
                        and self.controls.get(access_id) is ws and self.remote.speakers):
                    # Explicit exit skips the reconnect grace for older booths and network loss.
                    self.remote.speakers.set_live(access_id, "")
                if msg.type != WSMsgType.TEXT:
                    break
                try:
                    data = msg.json()
                    waiting = self.waiting.get(access_id)
                    if waiting:
                        if not isinstance(data, dict) or not waiting.accepts(time.monotonic()):
                            break
                        if "event" in data:
                            continue  # No remote, control, attachments or Live events before pairing.
                    if isinstance(data, dict) and data.get("event") == "canva_code":
                        if self.controls.get(access_id) is ws and self.booth(access_id)["enabled"]:
                            source = data.get("source")
                            if isinstance(source, str) and re.fullmatch("[0-9a-f]{64}", source):
                                code = self.remote.register(access_id, source, data.get("presentation"))
                                await ws.send_json({"event": "canva_code", "source": source, "code": code})
                        continue
                    if isinstance(data, dict) and data.get("event") == "laptop_code":
                        if self.controls.get(access_id) is ws and self.booth(access_id)["enabled"]:
                            await ws.send_json({"event": "laptop_code", "code": self.laptop.code(access_id)})
                        continue
                    if isinstance(data, dict) and data.get("event") == "laptop_answer":
                        if self.controls.get(access_id) is ws:
                            self.laptop.answer(access_id, data)
                        continue
                    if isinstance(data, dict) and data.get("event") == "service":
                        if self.controls.get(access_id) is ws and self.booth(access_id)["enabled"] and self.remote.speakers:
                            self.remote.speakers.service(access_id, data)
                        continue
                    if isinstance(data, dict) and data.get("event") == "speaker_video":
                        if self.controls.get(access_id) is ws and self.booth(access_id)["enabled"] and self.remote.speakers:
                            self.remote.speakers.video(access_id, data)
                        continue
                    if isinstance(data, dict) and data.get("event") == "phone":
                        if self.controls.get(access_id) is ws and self.booth(access_id)["enabled"]:
                            await self.remote.agent(access_id, data)
                        continue
                    if self.plan_notifications and isinstance(data, dict) and data.get("event") == "plans_changed":
                        if self.booth(access_id)["enabled"]:
                            self.plans_changed(access_id)
                            if self.plan and self.controls.get(access_id) is ws:
                                self.plan.library.request(access_id)
                        continue
                    if isinstance(data, dict) and data.get("event") == "plan_progress":
                        if self.plan and self.controls.get(access_id) is ws and self.booth(access_id)["enabled"]:
                            self.plan.file_sync.progress(access_id, data.get("files"))
                        continue
                    if isinstance(data, dict) and data.get("event") == "plan_files_removed":
                        if (self.plan_assets and self.controls.get(access_id) is ws
                                and "fileRemoval" in self.plan_features.get(access_id, ())):
                            self.plan_assets.removed_at_booth(access_id, data.get("ids"))
                        continue
                    name, code, enabled = clean(data["name"], 80), data["passcode"], data["enabled"]
                    pin = data.get("pairingCode", "")
                    if not isinstance(pin, str) or pin and not PIN.fullmatch(pin):
                        break
                    if not name or not isinstance(code, str) or not (CODE.fullmatch(code) or pin and pin == code) or not isinstance(enabled, bool):
                        break
                except (ValueError, KeyError, TypeError, RecursionError):
                    break
                code_hash = self.digest("code", access_id, code)
                pin_hash = self.digest("code", access_id, pin) if pin else ""
                alias = ((waiting and waiting.alias) or self.short_id(access_id)) if pin else ""
                extra = {"accessId": alias, "devices": []} if alias else {}
                if waiting:
                    waiting.name = name
                    waiting.code_hash = code_hash if enabled else ""
                    waiting.pin_hash = pin_hash if enabled else ""
                    waiting.alias = alias
                    waiting.seen = time.monotonic()
                    waiting.capabilities = {k: data[k] for k in (
                        "frameRate", "planFiles", "planFeatures", "browserControl", "controlEpoch", "liveRundown"
                    ) if k in data}
                    # The desktop can now tell the operator that the gateway is
                    # reachable. Do not allocate any remote links or grants yet.
                    await ws.send_json({"event": "state", "entries": [], **extra})
                    continue
                prev = self.booth(access_id)
                self.db.execute("UPDATE booths SET name=?, passcode=?, enabled=?, last_online=? WHERE id=?",
                                (name, code_hash, enabled, int(time.time()), access_id))
                self.store_rate(access_id, data)
                self.store_code(access_id, alias, pin_hash)
                self.db.commit()
                if prev["enabled"] and (not enabled or prev["passcode"] != code_hash):
                    await self.revoke_booth(access_id)
                connected = access_id not in self.controls
                previous_epoch = self.control_booths.get(access_id)
                self.online(access_id, ws, enabled, data)
                current_epoch = self.control_booths.get(access_id)
                if connected or previous_epoch != current_epoch:
                    self.db.execute("""UPDATE browser_sessions SET control_epoch=NULL
                                       WHERE booth=? AND control_epoch IS NOT ?""",
                                    (access_id, str(current_epoch) if current_epoch is not None else None))
                    self.db.commit()
                    for grant in list(self.grants.values()):
                        if grant.booth == access_id and grant.requested_control and grant.control_epoch != current_epoch:
                            grant.requested_control = False
                            if grant.operating and grant.active is not None:
                                await grant.active.close(code=1000, message=b"Booth took control")
                if connected or bool(prev["enabled"]) != enabled:
                    self.plans_changed(access_id)
                    if enabled and self.plan:
                        # A Bible installed at the booth becomes available on the next start.
                        with self.db:
                            self.db.execute("UPDATE plan_library_queue SET issue='' WHERE booth=? AND issue='passage'",
                                            (access_id,))
                        self.plan.library.request(access_id)
                if alias and enabled:
                    extra["devices"] = self.devices(access_id)
                await ws.send_json({"event": "state", "entries": self.rows(access_id), **extra, "planNotifications": self.plan_notifications,
                                    "speakerLinks": self.remote.speakers.links(access_id) if enabled and self.remote.speakers else [],
                                    "phoneCode": self.remote.address(access_id) if enabled else ""})
                if self.plan and (connected or enabled != bool(prev["enabled"])):
                    self.plan.file_sync.reset(access_id)
                    if enabled:
                        self.plan.file_sync.wake.set()
                if self.plan_assets and enabled and access_id in self.plan_file_booths:
                    await self.plan_assets.kick(access_id, ws)
        finally:
            self.connecting.discard(access_id)
            self.waiting.pop(access_id, None)
            if self.controls.get(access_id) is ws:
                self.controls.pop(access_id, None)
                if self.remote.speakers:
                    self.remote.speakers.disconnected(access_id)
                self.control_booths.pop(access_id, None)
                self.plans_changed(access_id)
                self.plan_file_booths.discard(access_id)
                self.plan_features.pop(access_id, None)
                if self.plan:
                    self.plan.file_sync.reset(access_id)
                if self.plan_assets:
                    self.plan_assets.inflight.pop(access_id, None)
                self.db.execute("UPDATE booths SET last_online = ? WHERE id = ?", (int(time.time()), access_id))
                self.db.commit()
                await self.revoke_booth(access_id, forget=False)
        return ws

    async def core(self, request):
        self.check_origin(request)
        await self.cleanup()
        token = self.browser_key(request)
        grant = self.browser_grant(request)
        # A browser can reconnect on the close frame before the old relay has
        # released its slot. Recheck the session and ownership after teardown.
        if grant and grant.active is not None and grant.active.closed:
            await grant.finished.wait()
            grant = self.browser_grant(request)
        if not grant or grant.active is not None:
            raise web.HTTPUnauthorized()
        booth = self.booth(grant.booth)
        control = self.controls.get(grant.booth)
        if not control or not booth["enabled"]:
            raise web.HTTPServiceUnavailable()
        grant.device, grant.ip, grant.location = self.client(request)
        browser = self.websocket(heartbeat=15, max_msg_size=MAX_FRAME)
        grant.active = browser
        grant.operating = (grant.requested_control and grant.control_epoch is not None
                           and self.control_booths.get(grant.booth) == grant.control_epoch
                           and not self.control_claimed(grant.booth, grant.control_epoch, except_grant=grant))
        if grant.operating:
            grant.claim_until = 0.0
        grant.agent = asyncio.get_running_loop().create_future()
        grant.finished = asyncio.Event()
        grant.tunnel = secrets.token_urlsafe(32)
        self.tunnels[grant.tunnel] = token
        try:
            await browser.prepare(request)
            await control.send_json({"event": "open", "session": grant.tunnel, "operate": grant.operating,
                                     "control_epoch": grant.control_epoch if grant.operating else None})
            target = await asyncio.wait_for(grant.agent, timeout=6)
            if self.grants.get(token) is not grant:
                return browser
            source = "mypresenter_web_control" if grant.operating else "mypresenter_web"
            self.record(grant.booth, source, (grant.device, grant.ip, grant.location))
            await control.send_json({"event": "state", "entries": self.rows(grant.booth)})
            remaining = max(0, grant.expires - time.time())
            async with asyncio.timeout(remaining):
                await self.relay(browser, target)
        except (TimeoutError, ConnectionError):
            pass
        except asyncio.CancelledError:
            if token in self.grants:
                raise
        finally:
            self.tunnels.pop(grant.tunnel, None)
            grant.active = None
            grant.operating = False
            grant.agent = None
            target, grant.target = grant.target, None
            grant.finished.set()
            if target:
                await target.close()
            await browser.close()
        return browser

    @staticmethod
    async def relay(browser, target):
        async def pump(source, sink):
            async for msg in source:
                if msg.type != WSMsgType.BINARY:
                    return
                await sink.send_bytes(msg.data)
        tasks = [asyncio.create_task(pump(browser, target)), asyncio.create_task(pump(target, browser))]
        try:
            await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
        finally:
            for task in tasks:
                task.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)

    async def agent_core(self, request):
        nonce = request.headers.get("X-Booth-Session", "")
        token = self.tunnels.get(nonce, "")
        grant = self.grants.get(token)
        if not grant or not grant.agent or grant.agent.done() or grant.target or not self.agent_ok(request, self.booth(grant.booth)):
            raise web.HTTPForbidden()
        target = self.websocket(heartbeat=15, max_msg_size=MAX_FRAME)
        # A slow upgrade can outlive the browser and its one-use session.
        agent, finished = grant.agent, grant.finished
        grant.target = target
        self.tunnels.pop(nonce, None)
        await target.prepare(request)
        if grant.agent is agent and grant.target is target and not agent.done():
            agent.set_result(target)
            # The browser handler owns both readers. This handler keeps the upgrade alive.
            await finished.wait()
        await target.close()
        return target

    def plan_account(self, request):
        key = request.headers.get("Authorization", "").removeprefix("Bearer ")
        account = clean(request.headers.get("X-Plan-Account"), 150)
        if not self.plan_key or not account or not hmac.compare_digest(key, self.plan_key):
            raise web.HTTPUnauthorized()
        return account

    @staticmethod
    def plan_client(request):
        addr = ""
        with suppress(ValueError):
            addr = str(ipaddress.ip_address(request.headers.get("X-Plan-IP", "")))
        return (clean(request.headers.get("X-Plan-Device"), 80) or "Browser", addr,
                clean(request.headers.get("X-Plan-Location"), 96))

    def plan_list(self, account):
        results = self.db.execute("""
          SELECT b.id, b.name, p.alias, b.enabled, b.last_online FROM pairings p JOIN booths b ON b.id=p.booth
          WHERE p.account = ? ORDER BY COALESCE(NULLIF(p.alias,''), b.name), b.id
        """, (account,))
        return [dict(r) | {"online": bool(r["enabled"] and r["id"] in self.controls)} for r in results]

    async def plan_booths(self, request):
        account = self.plan_account(request)
        if request.method == "POST":
            await self.pair(request, account, self.plan_client(request))
        return web.json_response(self.plan_list(account), headers={"Cache-Control": "no-store"})

    async def pair(self, request, account, client):
        booth, client = await self.verify(request, account, client)
        self.db.execute("INSERT OR IGNORE INTO pairings(account,booth) VALUES (?,?)", (account, booth["id"]))
        self.record(booth["id"], "myplan", client)
        if self.plan:
            self.plan.library.request(booth["id"])
        control = self.controls.get(booth["id"])
        if control and not control.closed:
            with suppress(ConnectionError):
                await control.send_json({"event": "state", "entries": self.rows(booth["id"])})
        return booth["id"]

    async def plan_alias(self, request):
        account = self.plan_account(request)
        self.rename_pair(request.match_info["id"], account, (await object_body(request)).get("alias"))
        return web.json_response(self.plan_list(account), headers={"Cache-Control": "no-store"})

    def rename_pair(self, booth, account, alias):
        result = self.db.execute("UPDATE pairings SET alias=? WHERE account=? AND booth=?",
                                 (clean(alias, 80), account, booth))
        if not result.rowcount:
            raise web.HTTPNotFound()
        self.db.commit()

    async def plan_exchange(self, booth, client, action=None, *, expected_epoch=None, limit=12):
        """Keep a short queue while a browser catches up to the same booth."""
        waiting = self.plan_waiters.get(booth, 0)
        if waiting >= 3:
            raise web.HTTPTooManyRequests(headers={"Retry-After": "1"})
        lock = self.plan_locks.setdefault(booth, asyncio.Lock())
        self.plan_waiters[booth] = waiting + 1
        try:
            async with asyncio.timeout(4):
                await lock.acquire()
        except TimeoutError:
            raise web.HTTPTooManyRequests(headers={"Retry-After": "1"}) from None
        finally:
            left = self.plan_waiters[booth] - 1
            if left:
                self.plan_waiters[booth] = left
            else:
                self.plan_waiters.pop(booth, None)
                if not lock.locked():
                    self.plan_locks.pop(booth, None)
        try:
            return await self.plan_call(booth, client, action, expected_epoch=expected_epoch, limit=limit)
        finally:
            lock.release()
            if booth not in self.plan_waiters:
                self.plan_locks.pop(booth, None)

    async def plan_call(self, booth, client, action, *, expected_epoch, limit):
        """One bounded application request on the booth's preparation channel."""
        control = self.controls.get(booth)
        device = self.booth(booth)
        if not control or control.closed or not device or not device["enabled"]:
            raise web.HTTPServiceUnavailable()
        token = secrets.token_urlsafe(32)
        grant = Grant(booth, int(time.time()) + limit + 6, *client, plan=True)
        grant.agent = asyncio.get_running_loop().create_future()
        grant.finished = asyncio.Event()
        grant.tunnel = secrets.token_urlsafe(32)
        # A long import has its own connection. Short plan reads, edits and
        # attachment confirmations still use the normal serialized queue.
        importing = isinstance(action, dict) and ("importDeck" in action or "importPlanAttachment" in action)
        if not importing:
            self.plan_busy.add(booth)
        self.grants[token] = grant
        self.tunnels[grant.tunnel] = token
        try:
            async with asyncio.timeout(limit):
                await control.send_json({"event": "open", "session": grant.tunnel, "plan": True})
                target = await asyncio.wait_for(grant.agent, timeout=5)
                await target.send_json({"hello": {"client": "myPlan", "protocolMajor": 1, "protocolMinor": 14}})
                epoch = ""
                protocol_minor = 0
                sent = editing = changed = False
                async for packet in target:
                    if packet.type != WSMsgType.TEXT:
                        break
                    response = packet.json()
                    if "welcome" in response:
                        welcome = response["welcome"]
                        if welcome.get("protocolMinor", 0) < 14:
                            raise web.HTTPServiceUnavailable(text="Update myPresenter on the booth PC to use myPlan.")
                        epoch = welcome.get("session", "")
                        protocol_minor = welcome.get("protocolMinor", 0)
                        if expected_epoch is not None and expected_epoch != epoch:
                            raise web.HTTPConflict(text="The booth restarted. Load the latest version.")
                    if "snapshot" in response:
                        snapshot = response["snapshot"]
                        plan_defaults(snapshot)
                        snapshot["planCategories"] = protocol_minor >= 20
                        snapshot["planProtocol"] = protocol_minor
                        if sent:
                            # A replacement snapshot must not submit the same request twice.
                            changed = editing
                            continue
                        if not action:
                            return snapshot, epoch
                        if self.plan and action is self.plan.library:
                            async def read_library(body, number):
                                await target.send_json({"request": {"id": str(number), **body}})
                                while True:
                                    message = await target.receive()
                                    if message.type != WSMsgType.TEXT:
                                        raise web.HTTPServiceUnavailable()
                                    reply = message.json().get("response", {})
                                    if str(reply.get("id")) == str(number):
                                        return reply

                            async def read_song(ident, number):
                                reply = await read_library({"getPresentation": {"id": ident}}, number)
                                return reply.get("presentation", {})

                            if ("planMaterials" in self.plan_features.get(booth, ()) and
                                    not self.plan.speakers.live(booth) and self.plan.library.permitted(booth)):
                                media = await read_library({"listMedia": {}}, 10000)
                                if self.controls.get(booth) is control and self.plan.library.permitted(booth):
                                    self.plan.library.remember_media(booth, media)
                            return await self.plan.library.read(booth, control, snapshot, epoch, read_song)
                        body = action(snapshot) if callable(action) else action
                        self.record(booth, "myplan", client)
                        await control.send_json({"event": "state", "entries": self.rows(booth)})
                        await target.send_json({"request": {"id": "1", **body}})
                        sent = True
                        editing = self.plan is not None and ("editRundown" in body or "editTemplate" in body)
                    if editing and "event" in response:
                        changed |= self.plan.library.apply_change(snapshot, response["event"])
                    if sent and response.get("response", {}).get("id") in ("1", 1):
                        # The core sends committed documents before the receipt. Keep them even
                        # if the PC shuts down before the delayed plans_changed notification.
                        if changed and "done" in response["response"] and self.controls.get(booth) is control:
                            plan_defaults(snapshot)
                            self.plan.library.remember(booth, snapshot, epoch)
                            done = response["response"]["done"]
                            kind = "editTemplate" if "editTemplate" in body else "editRundown"
                            saved = self.plan.document(snapshot, kind, body[kind]["id"])
                            if saved and saved.get("revision") == done.get("revision"):
                                response["response"]["committed"] = saved
                        return response["response"], epoch
        except (TimeoutError, ConnectionError, ValueError, ClientError):
            pass
        except asyncio.CancelledError:
            if token in self.grants:
                raise
        finally:
            if not importing:
                self.plan_busy.discard(booth)
            grant.finished.set()
            await self.revoke(token)
        raise web.HTTPServiceUnavailable(text="The booth hasn’t confirmed the request. Check the latest version before trying again.")

    async def plan_lyrics(self, request):
        account = self.plan_account(request)
        return await self.review_lyrics(account, await object_body(request))

    @staticmethod
    def lyric_action(data):
        if "draft" in data:
            draft = data["draft"]
            if not isinstance(draft, dict) or draft.get("library") not in ("Song", "SING"):
                raise web.HTTPBadRequest()
            if data.get("slideBreaks") is True:
                action, field = {"fitSavedLyrics": {"draft": draft}}, "songProposal"
            else:
                action = {"checkLyrics": {
                    "draft": draft, "skipWording": data.get("wording") is False,
                    "skipSections": data.get("songMap") is False,
                }}
                field = "lyricReview"
        else:
            name, lyric = data.get("title", ""), data.get("text")
            if not isinstance(name, str) or len(name) > 200 or not isinstance(lyric, str) or not lyric.strip() or len(lyric) > 32000:
                raise web.HTTPBadRequest()
            limit = data.get("linesPerSlide", 0)
            if type(limit) is not int or limit not in range(5):
                raise web.HTTPBadRequest()
            action = {"proposeSong": {
                "name": name, "text": lyric, "library": "Song", "autoReflow": not limit,
                **({"linesPerSlide": limit} if limit else {}),
                "reportSectionIssues": True, "checkReferences": True, "reviewOnly": data.get("reviewOnly") is True,
            }}
            field = "songProposal"
        return action, field

    @staticmethod
    def checked_lyrics(result):
        # Older cores can return local spelling suggestions alongside a
        # failed online lookup. Never turn that into a prepared song.
        if result.get("review", result).get("status") in (3, "LYRIC_REFERENCE_STATUS_UNAVAILABLE"):
            raise web.HTTPServiceUnavailable(text="The online lyric service is unavailable. Try again.")
        return result

    async def review_lyrics(self, account, data):
        if not self.lyrics_core:
            raise web.HTTPServiceUnavailable(text="Lyric review unavailable. Try again later.")
        self.spend(f"lyrics:{account}", 30, 600)
        action, field = self.lyric_action(data)
        response = await self.preparation_call(action)
        if "error" in response:
            return web.json_response(response["error"], status=422, headers={"Cache-Control": "no-store"})
        if field not in response:
            raise web.HTTPServiceUnavailable(text="Lyric review unavailable. Try again later.")
        return web.json_response(self.checked_lyrics(response[field]), headers={"Cache-Control": "no-store"})

    async def preparation_call(self, action):
        """Use the local read-only worker. Callers construct requests from validated fields."""
        if not self.lyrics_core:
            raise web.HTTPServiceUnavailable(text="Preparation is unavailable. Try again later.")
        if self.lyric_slots.locked():
            raise web.HTTPTooManyRequests(headers={"Retry-After": "4"})
        try:
            async with self.lyric_slots, asyncio.timeout(40):
                async with ClientSession(timeout=ClientTimeout(sock_connect=2)) as session:
                    async with session.ws_connect(self.lyrics_core, max_msg_size=MAX_FRAME) as core:
                        await core.send_json({"hello": {"client": "myPlan", "protocolMajor": 1, "protocolMinor": 14}})
                        welcome = await core.receive_json()
                        if welcome.get("welcome", {}).get("protocolMinor", 0) < 14:
                            raise web.HTTPServiceUnavailable(text="Lyric review requires an update. Contact your administrator.")
                        await core.send_json({"request": {"id": "1", **action}})
                        async for message in core:
                            if message.type != WSMsgType.TEXT:
                                break
                            response = message.json().get("response", {})
                            if response.get("id") != "1":
                                continue
                            return response
        except (ClientError, TimeoutError, ValueError):
            pass
        raise web.HTTPServiceUnavailable(text="Preparation is unavailable. Try again later.")

    def app(self, web_path=None, plan=None):
        middlewares = []
        if web_path:
            root = Path(web_path).resolve(strict=True)
            headers = {"Cache-Control": "no-cache", "Cross-Origin-Opener-Policy": "same-origin",
                       "Cross-Origin-Embedder-Policy": "require-corp"}

            @web.middleware
            async def presenter_bundle(request, handler):
                if request.host.lower() != urlsplit(self.origin).netloc.lower():
                    return await handler(request)
                path = request.path
                if request.method not in ("GET", "HEAD") or path.startswith(("/agent/", "/internal/", "/remote/slides/", "/remote/speaker/", "/laptop/")) or path in ("/access/core", "/remote/", "/remote/step", "/remote/controller.js", "/remote/qr.js", "/laptop") or re.fullmatch("/[a-zA-Z][0-9]{3}/?", path):
                    return await handler(request)
                if path in ("/access/", "/access"):
                    raise web.HTTPPermanentRedirect("/")
                if path == "/":
                    return web.FileResponse(root / "index.html", headers=headers)
                parts = path.lstrip("/").split("/")
                if not all(part and not part.startswith(".") for part in parts):
                    raise web.HTTPNotFound()
                asset = root.joinpath(*parts).resolve()
                if not asset.is_relative_to(root) or not asset.is_file():
                    raise web.HTTPNotFound()
                return web.FileResponse(asset, headers=headers)

            middlewares.append(presenter_bundle)
        app = web.Application(client_max_size=128 * 1024, middlewares=middlewares)
        app.on_shutdown.append(self.shutdown)
        app.router.add_get("/remote/", self.remote.view)
        app.router.add_get("/remote/controller.js", self.remote.controller)
        app.router.add_get("/remote/qr.js", self.remote.controller)
        app.router.add_get("/remote/step", self.remote.connect)
        app.router.add_get("/remote/slides/{album:[0-9a-f]{32}}/{index:[0-9]{1,3}}", self.remote.thumbnail)
        app.router.add_get("/agent/slide-images", self.remote.upload)
        app.router.add_get("/{code:[a-zA-Z][0-9]{3}}{slash:/?}", self.remote.view)
        self.laptop.routes(app)
        app.router.add_post("/access/session", self.session)
        app.router.add_post("/access/resume", self.resume)
        app.router.add_delete("/access/session", self.logout)
        app.router.add_post("/access/control", self.handover)
        app.router.add_get("/access/core", self.core)
        app.router.add_post("/access/documents/{doc}/items/{item}/attachments", self.web_upload)
        app.router.add_post("/access/media", self.web_media)
        app.router.add_get("/agent/control/{id}", self.control)
        app.router.add_delete("/agent/devices/{id}/{device}", self.disconnect)
        app.router.add_get("/agent/core", self.agent_core)
        app.router.add_get("/internal/plan/booths", self.plan_booths)
        app.router.add_post("/internal/plan/booths", self.plan_booths)
        app.router.add_patch("/internal/plan/booths/{id}", self.plan_alias)
        app.router.add_post("/internal/plan/lyrics", self.plan_lyrics)
        path = self.db.execute("PRAGMA database_list").fetchone()["file"]
        backup_root = os.environ.get("MP_BACKUP_DIR") or (path and path + ".backups")
        if backup_root:
            self.backups = Backups(self, backup_root)
            self.backups.routes(app, plan)
        if plan:
            self.plan = plan
            plan.routes(app)
        return app


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--database", required=True)
    parser.add_argument("--origin", required=True)
    parser.add_argument("--web-path")
    parser.add_argument("--plan-origin")
    parser.add_argument("--faithflow-api")
    parser.add_argument("--church-id")
    parser.add_argument("--port", type=int, default=8074)
    parser.add_argument("--trusted-proxy")
    args = parser.parse_args()
    gateway = Gateway(args.database, os.environ["MP_GATEWAY_KEY"], os.environ["MP_ENROLLMENT_KEY"],
                      args.origin, os.environ.get("MP_PLAN_SERVICE_KEY"), args.trusted_proxy,
                      os.environ.get("MP_PLAN_LYRICS_CORE"))
    plan = None
    if args.plan_origin:
        from myplan import MyPlan
        plan = MyPlan(gateway, args.plan_origin, args.faithflow_api, args.church_id)
    web.run_app(gateway.app(args.web_path, plan), host="127.0.0.1", port=args.port,
                access_log=None, shutdown_timeout=4, loop=new_event_loop())


if __name__ == "__main__":
    main()
