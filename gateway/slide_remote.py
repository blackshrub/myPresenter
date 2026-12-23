"""Persistent Canva addresses. Only a matching live visit has a control channel."""
import asyncio
import hashlib
import json
import re
import secrets
import time
from contextlib import suppress
from dataclasses import dataclass, field
from urllib.parse import urlsplit

from aiohttp import WSMsgType, web

import build_remote


@dataclass
class Invitation:
    booth: str
    digest: str
    code: str
    expires: float | None
    speaker: str = ""
    card: list | None = None
    viewers: dict = field(default_factory=dict)
    device: str = ""
    socket: web.WebSocketResponse | None = None
    queue: asyncio.Queue = field(default_factory=lambda: asyncio.Queue(maxsize=8))
    position: str = ""
    timer: str = ""
    video: str = ""
    album: str = ""
    images: dict = field(default_factory=dict)
    arrivals: dict = field(default_factory=dict)
    following: bool = False
    grace: asyncio.TimerHandle | None = None

    def change_album(self, album):
        if album != self.album:
            for event in self.arrivals.values():
                event.set()
            self.arrivals.clear()
            self.images.clear()
            self.album = album


class SlideRemote:
    def __init__(self, gateway):
        self.gateway = gateway
        gateway.db.execute("""CREATE TABLE IF NOT EXISTS canva_remotes (
            booth TEXT NOT NULL, source TEXT NOT NULL, code TEXT NOT NULL UNIQUE,
            PRIMARY KEY (booth,source))""")
        gateway.db.execute("""CREATE TABLE IF NOT EXISTS remote_presentations (
            booth TEXT NOT NULL, presentation TEXT NOT NULL, code TEXT NOT NULL REFERENCES canva_remotes(code),
            PRIMARY KEY (booth,presentation))""")
        self.speakers = None
        self.waiting = {}
        self.codes = {}
        self.rooms = {}
        self.page, controller = build_remote.build()
        self.scripts = {
            path: (body, hashlib.sha256(body).hexdigest())
            for path, body in (("/remote/controller.js", controller), ("/remote/qr.js", build_remote.qr_reader()))
        }

    def lookup(self, booth, source):
        row = self.gateway.db.execute("SELECT code FROM canva_remotes WHERE booth=? AND source=?",
                                      (booth, source)).fetchone()
        return row[0] if row else ""

    def persistent(self, code):
        return self.gateway.db.execute("SELECT 1 FROM canva_remotes WHERE code=?", (code,)).fetchone()

    def presentation_code(self, code):
        # Revoked speaker links stay reserved. They must never become deck links.
        if self.speakers and self.speakers.is_invitation(code):
            return None
        row = self.gateway.db.execute("""SELECT r.*, b.name FROM canva_remotes r
            JOIN booths b ON b.id=r.booth WHERE r.code=? AND b.enabled=1""", (code,)).fetchone()
        return row if row and re.fullmatch("[0-9a-f]{64}", row["source"]) else None

    def temporary(self, code):
        return any(
            r.code == code and r.expires is not None and r.expires > time.monotonic() and not r.device
            for r in self.rooms.values())

    def bind(self, booth, code, presentation):
        if not code or not isinstance(presentation, str) or not 0 < len(presentation) <= 256:
            return
        with self.gateway.db:
            self.gateway.db.execute("""INSERT INTO remote_presentations(booth,presentation,code)
                SELECT booth,?,code FROM canva_remotes WHERE booth=? AND code=?
                ON CONFLICT(booth,presentation) DO UPDATE SET code=excluded.code WHERE code!=excluded.code""",
                (presentation, booth, code))

    def register(self, booth, source, presentation):
        if self.speakers:
            return self.speakers.register_deck(booth, source, presentation, self.speakers.plan.library.cached(booth))
        code = self.assign(booth, source)
        self.bind(booth, code, presentation)
        return code

    def assign(self, booth, source):
        code = self.lookup(booth, source)
        if not code:
            try:
                self.gateway.spend("canva:" + booth, 120, 3600)
            except web.HTTPTooManyRequests:
                return ""
            code = self.available()
            if code:
                self.gateway.db.execute("INSERT INTO canva_remotes VALUES(?,?,?)", (booth, source, code))
                self.gateway.db.commit()
        return code

    def available(self):
        start = secrets.randbelow(26000)
        for offset in range(26000):
            slot = (start + offset) % 26000
            code = chr(97 + slot // 1000) + f"{slot % 1000:03d}"
            if (code not in self.codes.values() and all(r.code != code for r in self.rooms.values())
                    and not self.persistent(code)
                    and not (self.speakers and self.speakers.demo and code in self.speakers.demo.codes)):
                return code
        return ""

    def address(self, booth):
        if booth not in self.codes:
            self.codes[booth] = self.available()
        return self.codes.get(booth, "")

    def end(self, booth, *, forget=False):
        if forget:
            self.codes.pop(booth, None)
        room = self.rooms.pop(booth, None)
        if room:
            room.change_album("")
            if room.grace:
                room.grace.cancel()
            for viewer in room.viewers:
                asyncio.create_task(viewer.close(code=1012))
            if room.socket is not None:
                asyncio.create_task(room.socket.close(code=1008))

    async def send(self, room, body):
        control = self.gateway.controls.get(room.booth)
        if control is None or self.rooms.get(room.booth) is not room:
            return False
        await control.send_json({"event": "phone", "digest": room.digest, "body": body})
        return True

    async def agent(self, booth, message):
        digest, body = message.get("digest"), message.get("body")
        if not isinstance(digest, str) or not re.fullmatch("[0-9a-f]{64}", digest) or not isinstance(body, str):
            return
        if body.startswith("open "):
            card = message.get("card")
            alias = self.speakers.alias(booth, card) if self.speakers else ""
            if alias and self.speakers.live(booth) != card[0]:
                alias = ""
            code = self.lookup(booth, body[5:]) or ""
            if (code and self.speakers and not alias and isinstance(card, list) and len(card) == 2
                    and self.speakers.live(booth) == card[0] and not self.speakers.is_invitation(code)):
                # Older booths send the verified card only when the presentation starts.
                _, item = self.speakers.presentation(self.speakers.plan.library.cached(booth), *card)
                if item:
                    self.register(booth, body[5:], item.get("presentation", {}).get("presentationId"))
                    alias = self.speakers.alias(booth, card)
            if code and self.speakers and self.speakers.is_invitation(code):
                # A speaker invitation follows only the exact live card via its alias.
                code = ""
            if code or alias:
                self.end(booth)
                self.rooms[booth] = Invitation(booth, digest, code, None, speaker=alias, card=card)
                if alias:
                    current, cue = self.speakers.playback.get(booth, ("", {}))
                    if alias == current and not cue.get("playing"):
                        self.rooms[booth].video = json.dumps({"videoCue":cue})
                for address in (code, alias):
                    for waiter in self.waiting.get(address, ()):
                        waiter.set()
            return
        if body == "open":
            self.end(booth)
            code = self.codes.pop(booth, "")
            self.rooms[booth] = Invitation(booth, digest, code, time.monotonic() + 120)
            # Reserve the next unique address while the current QR is open.
            await self.gateway.controls[booth].send_json({"event": "state", "entries": self.gateway.rows(booth),
                "phoneCode": self.address(booth), "planNotifications": self.gateway.plan_notifications})
            return
        room = self.rooms.get(booth)
        if not room or room.digest != digest:
            return
        if body == "stop":
            self.end(booth)
        elif body == "ping":
            await self.send(room, "pong")
            # A paused timer or a long slide still has a real booth ping every 5 s.
            for viewer, queue in room.viewers.items():
                if viewer.get("pulse") and not queue.full():
                    queue.put_nowait('{"pulse":true}')
            if room.socket is not None and room.socket.get("pulse") and not room.queue.full():
                room.queue.put_nowait('{"pulse":true}')
        elif (room.device or room.following) and len(body) <= 2304 and body.startswith("{"):
            try:
                update = json.loads(body)
            except ValueError:
                return
            if not isinstance(update, dict):
                return
            if "timer" in update:
                room.timer = body
            else:
                room.change_album(update.get("album", ""))
                room.position = body
            for viewer, queue in room.viewers.items():
                if queue.full():
                    asyncio.create_task(viewer.close(code=1012))
                else:
                    queue.put_nowait(body)
            if room.socket is not None:
                if room.queue.full():
                    self.end(booth)
                else:
                    room.queue.put_nowait(body)

    async def upload(self, request):
        # The visit digest travels only on the authenticated booth connection.
        # An album ID from a phone grants no permission to replace a still.
        bearer = request.headers.get("Authorization", "")
        if not re.fullmatch("Bearer [a-f0-9]{64}", bearer):
            raise web.HTTPForbidden()
        room = next((r for r in self.rooms.values() if r.expires is None and r.following
                     and secrets.compare_digest("Bearer " + r.digest, bearer)), None)
        if room is None:
            raise web.HTTPForbidden()
        ws = self.gateway.websocket(heartbeat=10, max_msg_size=192 * 1024 + 33)
        await ws.prepare(request)
        async for frame in ws:
            if (self.rooms.get(room.booth) is not room or frame.type != WSMsgType.BINARY
                    or len(frame.data) < 33 or frame.data[:32] != room.album.encode()):
                break
            index, jpeg = frame.data[32], frame.data[33:]
            if index >= 250 or (jpeg and not jpeg.startswith(b"\xff\xd8\xff")):
                break
            room.images.setdefault(index, jpeg)
            if event := room.arrivals.pop(index, None):
                event.set()
            await ws.send_bytes(bytes([index]))
        return ws

    async def thumbnail(self, request):
        album = request.match_info["album"]
        index = int(request.match_info["index"])
        if self.speakers and self.speakers.demo:
            from remote_demo import ALBUM, SLIDES
            if album == ALBUM and index < len(SLIDES) and request.host.lower() == urlsplit(self.gateway.origin).netloc.lower():
                return web.Response(body=SLIDES[index], content_type="image/jpeg",
                                    headers={"Cache-Control":"private, max-age=600, immutable"})
        room = next((r for r in self.rooms.values() if r.album == album and r.viewers), None)
        if (room is None or index >= 250 or
                request.host.lower() != urlsplit(self.gateway.origin).netloc.lower()):
            raise web.HTTPNotFound()
        if index not in room.images:
            arrived = room.arrivals.setdefault(index, asyncio.Event())
            try:
                await asyncio.wait_for(arrived.wait(), 5)
            except TimeoutError:
                raise web.HTTPServiceUnavailable(headers={"Retry-After": "1"})
        if room.album != album or not (picture := room.images.get(index)):
            raise web.HTTPNotFound()
        return web.Response(body=picture, content_type="image/jpeg", headers={
            "Cache-Control": "private, max-age=600, immutable", "X-Content-Type-Options": "nosniff",
        })

    async def controller(self, request):
        if request.host.lower() != urlsplit(self.gateway.origin).netloc.lower():
            raise web.HTTPNotFound()
        script, digest = self.scripts[request.path]
        # The edge may serve the same source with different content encodings.
        headers = {"Cache-Control": "no-cache", "X-Content-Type-Options": "nosniff", "ETag": f'W/"{digest}"'}
        if any(tag.value in (digest, "*") for tag in request.if_none_match or ()):
            return web.Response(status=304, headers=headers)
        return web.Response(body=script, content_type="text/javascript", charset="utf-8", headers=headers)

    async def view(self, request):
        if request.host.lower() != urlsplit(self.gateway.origin).netloc.lower():
            raise web.HTTPNotFound()
        page = self.page
        if "code" not in request.match_info:
            page = build_remote.home(page)
        elif self.speakers:
            code = request.match_info["code"].lower()
            self.gateway.spend("speaker-view:"+self.gateway.client(request)[1], 30, 60)
            if self.speakers.is_invitation(code) or self.presentation_code(code):
                page = build_remote.speaker(page)
        return web.Response(body=page, content_type="text/html", charset="utf-8", headers={
            "Cache-Control": "no-store", "Referrer-Policy": "no-referrer", "X-Robots-Tag": "noindex",
            "Content-Security-Policy": "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; img-src 'self' data:; media-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'",
        })

    async def expire(self, room):
        if self.rooms.get(room.booth) is room and room.socket is None and not room.viewers:
            control = self.gateway.controls.get(room.booth)
            self.end(room.booth)
            if control:
                with suppress(ConnectionError):
                    await control.send_json({"event":"phone", "digest":room.digest, "body":"stop"})

    async def follow(self, ws, code, deck_device=None):
        # No timer on a presentation address. Wait for this exact source,
        # even if a different sermon starts while a speaker is on standby.
        room = next((r for r in self.rooms.values() if code in (r.code, r.speaker) and r.expires is None), None)
        previous = None
        deck = self.speakers.deck_waiting(deck_device, code) if deck_device else None
        while not room:
            ready = asyncio.Event()
            waiters = self.waiting.setdefault(code, set())
            waiters.add(ready)
            waiting = asyncio.create_task(ready.wait())
            closed = asyncio.create_task(ws.receive())
            try:
                if deck is not None:
                    state = next(deck, None)
                    if not state:
                        await ws.close(code=1008)
                        return ws
                else:
                    state = self.speakers.waiting(code) if self.speakers else {}
                if state != previous:
                    update = {"standby": True, **state}
                    # The phone ticks locally. Send a new baseline only on a state change.
                    started = update.pop("_segment_start", None)
                    if started is not None:
                        update["segmentElapsed"] = max(0, int(time.monotonic() - started))
                    await ws.send_json(update)
                    previous = state
                elif ws.get("watch") or (ws.get("pulse") and state.get("progress") and not state.get("stale")):
                    # standby() has rechecked booth telemetry. Never replay a saved rundown.
                    await ws.send_json({"pulse": True})
                timeout = 2 if state.get("locked") else 5 if ws.get("watch") else None
                await asyncio.wait([waiting, closed], timeout=timeout, return_when=asyncio.FIRST_COMPLETED)
                if closed.done():
                    return ws
            finally:
                waiters.discard(ready)
                if not waiters:
                    self.waiting.pop(code, None)
                waiting.cancel()
                closed.cancel()
                await asyncio.gather(waiting, closed, return_exceptions=True)
            room = next((r for r in self.rooms.values() if code in (r.code, r.speaker) and r.expires is None), None)
            if not room and not deck_device and (not state or not self.speakers.waiting(code)):
                await ws.close(code=1008)
                return ws
        queue = asyncio.Queue(maxsize=8)
        # A lost phone connection does not end a persistent booth visit.
        # Its digest, stream and previews expire with the deck or booth.
        first = not room.following
        room.following = True
        ws["code"] = code
        room.viewers[ws] = queue
        try:
            if first and not await self.send(room, "join"):
                return ws
            await self.drive(ws, room, queue)
        finally:
            room.viewers.pop(ws, None)
            if not room.viewers and self.rooms.get(room.booth) is room:
                if ws.get("left") or not ws.get("watch"):
                    await self.expire_active(room)
        return ws

    async def connect(self, request):
        gateway = self.gateway
        gateway.check_origin(request)
        gateway.spend("remote:" + gateway.client(request)[1], 30, 60)
        ws = gateway.websocket(heartbeat=5, max_msg_size=128)
        await ws.prepare(request)
        try:
            hello = await ws.receive(timeout=5)
        except TimeoutError:
            return ws
        if hello.type != WSMsgType.TEXT:
            return ws
        key, _, device = hello.data.partition(" ")
        if not re.fullmatch("[0-9a-f]{32}", device):
            return ws
        if request.query.get("pulse") == "1":
            # Negotiate before the first position. Older clients expect slide data only.
            ws["pulse"] = True
            ws["watch"] = request.query.get("watch") == "1"
            await ws.send_json({"pulse": True, **({"watch": True} if ws["watch"] else {})})
        typed = bool(re.fullmatch("[a-z][0-9]{3}", key))
        if typed and self.speakers and self.speakers.demo and key in self.speakers.demo.codes:
            return await self.speakers.demo.follow(ws, self.speakers.device(request), key)
        deck = self.presentation_code(key) if typed else None
        if typed and self.speakers and (deck or self.speakers.is_invitation(key)):
            owner = self.speakers.device(request)
            if deck and not self.speakers.deck_pair(owner, key):
                # Older clients have no device cookie. Keep the existing slide-only scope.
                return await self.follow(ws, key)
            if not deck and not self.speakers.paired(request, key):
                await ws.close(code=1008)
                return ws
            connections = self.speakers.connections.setdefault((owner, key), set())
            connections.add(ws)
            try:
                return await self.follow(ws, key, owner if deck else None)
            finally:
                connections.discard(ws)
                if not connections:
                    self.speakers.connections.pop((owner, key), None)
        digest = hashlib.sha256(key.encode()).hexdigest()
        room = next((r for r in self.rooms.values() if (
            r.code == key if typed else secrets.compare_digest(r.digest, digest)
        )), None)
        if deck:
            return await self.follow(ws, key)
        if (not room or (room.device and not secrets.compare_digest(room.device, device))
                or room.expires is None or (not room.position and time.monotonic() > room.expires)):
            await ws.close(code=1008)
            return ws
        if room.grace:
            room.grace.cancel()
        first = not room.device
        previous = room.socket
        room.device, room.socket = device, ws
        queue = room.queue = asyncio.Queue(maxsize=8)
        if previous is not None:
            asyncio.create_task(previous.close(code=1008))
        try:
            if first:
                if not await self.send(room, "join" if typed else key):
                    return ws
            await self.drive(ws, room, queue)
        finally:
            if room.socket is ws and self.rooms.get(room.booth) is room:
                room.socket = None
                # Brief cellular network changes can resume only on the original phone.
                room.grace = asyncio.get_running_loop().call_later(12, lambda: asyncio.create_task(self.expire(room)))
        return ws

    async def expire_active(self, room):
        await self.send(room, "stop")
        self.end(room.booth)

    async def drive(self, ws, room, queue):
        for cached in (room.position, room.timer, room.video):
            if cached:
                await ws.send_str(cached)

        async def writer():
            try:
                while True:
                    await ws.send_str(await queue.get())
            except ConnectionError:
                await ws.close()

        task = asyncio.create_task(writer())
        try:
            last = 0.
            async for frame in ws:
                if (room.socket is not ws and ws not in room.viewers) or frame.type != WSMsgType.TEXT:
                    break
                if frame.data == "leave":
                    ws["left"] = True
                    if room.expires is not None:
                        await self.expire_active(room)
                    break
                if not room.position or not re.fullmatch(r"(next|prev) [1-9][0-9]{0,15}", frame.data):
                    break
                # A delayed tap can arrive after reconnect. It must not use up
                # the debounce interval for the first tap on the confirmed page.
                if int(frame.data.split()[1]) != json.loads(room.position).get("seq"):
                    continue
                if time.monotonic() - last < 0.12:
                    continue
                last = time.monotonic()
                if not await self.send(room, frame.data):
                    break
        finally:
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task
