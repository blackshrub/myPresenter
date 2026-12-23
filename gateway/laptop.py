"""A guest speaker's laptop: a 4-digit code per booth, and the WebRTC offer and answer.

The media goes straight from the laptop to the booth PC when a path exists (the church LAN, or
through both routers), and otherwise through a TURN server: ours in MP_TURN_URLS, and FaithFlow's
on this host in MP_TURN2_URLS, which stands in when ours is down and also takes TLS on port 443 for
a network that lets only HTTPS out. The gateway serves the page, relays the SDP over the booth's
control socket, and gives the page a login for each server, signed with that server's secret in
MP_TURN_SECRET or MP_TURN2_SECRET (coturn's static-auth-secret). The booth gets only the servers'
addresses: it asks the first one that answers for its own public address and names it in the
answer, and the page's relay lets through only the addresses the answer names (core/src/laptop.rs).
"""
import asyncio
import base64
import hashlib
import hmac
import os
import re
import secrets
import time
from pathlib import Path
from urllib.parse import urlsplit

from aiohttp import web

ANSWER_SECONDS = 5
TURN_SECONDS = 24 * 3600
# Offers from one address in 10 minutes: after a drop the page tries again every few seconds.
OFFERS = 150
PAGE = re.compile(r"[A-Za-z0-9_-]{8,64}")
MAX_SDP = 16 * 1024
FPS = {"29.97": 29.97, "30": 30, "59.94": 59.94, "60": 60}
NO_STORE = {"Cache-Control": "no-store"}
PAGE_HEADERS = {
    "Cache-Control": "no-cache", "Referrer-Policy": "no-referrer", "X-Robots-Tag": "noindex",
    "X-Content-Type-Options": "nosniff",
    "Content-Security-Policy": "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; img-src data:; "
                               "connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
}


class Laptop:
    def __init__(self, gateway):
        self.gateway = gateway
        self.waiting = {}  # offer id -> (booth, answer future)
        self.servers = []  # (secret, urls) of each TURN server, ours first
        for name in ("MP_TURN", "MP_TURN2"):
            secret, urls = os.environ.get(name + "_SECRET", ""), os.environ.get(name + "_URLS", "")
            if secret and urls:
                self.servers.append((secret.encode(), urls.split(",")))
        root = Path(__file__).parent
        self.files = {"/laptop": ((root / "laptop.html").read_bytes(), "text/html"),
                      "/laptop/laptop.js": ((root / "laptop.js").read_bytes(), "text/javascript")}

    def routes(self, app):
        for path in self.files:
            app.router.add_get(path, self.file)
        app.router.add_get("/laptop/api/{code:[0-9]{4}}", self.lookup)
        app.router.add_post("/laptop/api/{code:[0-9]{4}}", self.offer)

    def code(self, booth):
        """The booth's code. It stays after a restart, so a laptop that reconnects still finds the booth."""
        db = self.gateway.db
        row = db.execute("SELECT code FROM laptop_codes WHERE booth = ?", (booth,)).fetchone()
        if row:
            return row["code"]
        taken = {r["code"] for r in db.execute("SELECT code FROM laptop_codes")}
        code = secrets.choice([c for c in map("{:04d}".format, range(10000)) if c not in taken])
        db.execute("INSERT INTO laptop_codes VALUES (?, ?)", (booth, code))
        db.commit()
        return code

    def turn(self, user):
        """A login for each TURN server that lasts TURN_SECONDS (coturn's REST API login)."""
        username = f"{int(time.time()) + TURN_SECONDS}:{user}"
        return [{"urls": urls, "username": username,
                 "credential": base64.b64encode(hmac.new(secret, username.encode(), hashlib.sha1).digest()).decode()}
                for secret, urls in self.servers]

    def answer(self, booth, data):
        ident = data.get("id")
        waiter = self.waiting.get(ident) if isinstance(ident, str) else None
        # Another booth's answer must not complete this request.
        if waiter and waiter[0] == booth and not waiter[1].done():
            waiter[1].set_result(data)

    def target(self, code):
        gateway = self.gateway
        row = gateway.db.execute("SELECT booth FROM laptop_codes WHERE code = ?", (code,)).fetchone()
        if row is None:
            raise web.HTTPNotFound()
        booth = row["booth"]
        # Older booths drop their control connection on an unknown event.
        if (booth not in gateway.controls or not gateway.booth(booth)["enabled"]
                or "laptop" not in gateway.plan_features.get(booth, ())):
            raise web.HTTPServiceUnavailable()
        return booth

    async def file(self, request):
        if request.host.lower() != urlsplit(self.gateway.origin).netloc.lower():
            raise web.HTTPNotFound()
        body, kind = self.files[request.path]
        return web.Response(body=body, content_type=kind, charset="utf-8", headers=PAGE_HEADERS)

    async def lookup(self, request):
        gateway = self.gateway
        gateway.spend("laptop:" + gateway.client(request)[1], 30, 600)
        booth = self.target(request.match_info["code"])
        row = gateway.db.execute("""SELECT b.name, r.rate FROM booths b
            LEFT JOIN booth_frame_rates r ON r.booth = b.id WHERE b.id = ?""", (booth,)).fetchone()
        return web.json_response({"booth": row["name"], "fps": FPS.get(row["rate"], 30), "ice": self.turn("laptop")},
                                 headers=NO_STORE)

    async def offer(self, request):
        gateway = self.gateway
        gateway.spend("laptop-offer:" + gateway.client(request)[1], OFFERS, 600)
        try:
            body = await request.json()
            sdp, page = body["sdp"], body["laptop"]
        except (ValueError, TypeError, KeyError):
            raise web.HTTPBadRequest() from None
        if not isinstance(sdp, str) or not sdp.startswith("v=0") or not sdp.isascii() or len(sdp) > MAX_SDP:
            raise web.HTTPBadRequest()
        # One share on the page: the booth lets it back in at once after its network dropped.
        if not isinstance(page, str) or not PAGE.fullmatch(page):
            raise web.HTTPBadRequest()
        booth = self.target(request.match_info["code"])
        ident = secrets.token_urlsafe(16)
        answer = asyncio.get_running_loop().create_future()
        self.waiting[ident] = booth, answer
        try:
            await gateway.controls[booth].send_json({"event": "laptop_offer", "id": ident, "sdp": sdp, "laptop": page,
                                                     **({"turn": {"urls": [url for _, urls in self.servers for url in urls]}} if self.servers else {})})
            reply = await asyncio.wait_for(answer, ANSWER_SECONDS)
        except ConnectionError:
            raise web.HTTPServiceUnavailable() from None
        except TimeoutError:
            raise web.HTTPGatewayTimeout() from None
        finally:
            del self.waiting[ident]
        if isinstance(reply.get("sdp"), str):
            return web.json_response({"sdp": reply["sdp"]}, headers=NO_STORE)
        if reply.get("error") == "busy":
            return web.json_response({"error": "busy"}, status=409, headers=NO_STORE)
        if reply.get("error") == "ended":  # The media team disconnected this share.
            return web.json_response({"error": "ended"}, status=410, headers=NO_STORE)
        raise web.HTTPBadRequest() if reply.get("error") == "bad" else web.HTTPServiceUnavailable()
