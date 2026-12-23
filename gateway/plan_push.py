"""Opt-in delivery receipts. A booth ACK must never wait for a push provider."""
import asyncio
import base64
import json
import logging
import os
import re
import time
from contextlib import suppress
from urllib.parse import urlsplit

from aiohttp import ClientSession, ClientTimeout, web
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
from pywebpush import Vapid, WebPusher

from access import object_body

NO_STORE = {"Cache-Control": "no-store"}
EXPO = "https://exp.host/--/api/v2/push/send"
# Only the browser push services we support. Never post to a supplied origin
# outside this list, follow redirects or forward a myPlan session credential.
WEB_PUSH = re.compile(
    r"https://(?:fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|"
    r"(?:[a-z0-9-]+\.)*push\.apple\.com|[a-z0-9-]+\.notify\.windows\.com)/[!-~]{1,2048}"
)
CHANNEL = "booth-receipts"


class PlanPush:
    def __init__(self, plan):
        self.plan = plan
        self.db = plan.db
        self.wake = asyncio.Event()
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_push_key (
                id INTEGER PRIMARY KEY CHECK(id=1), pem BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS plan_push_devices (
                session TEXT PRIMARY KEY REFERENCES plan_sessions(token) ON DELETE CASCADE,
                endpoint TEXT UNIQUE NOT NULL, auth TEXT, p256dh TEXT, language TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS plan_push_sources (
                version TEXT PRIMARY KEY, account TEXT NOT NULL, confirmed INTEGER NOT NULL DEFAULT 0);
            CREATE TRIGGER IF NOT EXISTS plan_push_removed AFTER DELETE ON plan_assets
                BEGIN DELETE FROM plan_push_sources WHERE version=OLD.blob; END;
            CREATE TRIGGER IF NOT EXISTS plan_push_replaced AFTER UPDATE OF blob ON plan_assets
                BEGIN DELETE FROM plan_push_sources WHERE version=OLD.blob; END;
            CREATE TABLE IF NOT EXISTS plan_push_queue (
                version TEXT NOT NULL REFERENCES plan_push_sources(version) ON DELETE CASCADE,
                session TEXT NOT NULL REFERENCES plan_push_devices(session) ON DELETE CASCADE,
                due INTEGER NOT NULL, attempts INTEGER NOT NULL DEFAULT 0,
                PRIMARY KEY(version,session));
        """)
        row = self.db.execute("SELECT pem FROM plan_push_key WHERE id=1").fetchone()
        if row:
            self.key = Vapid.from_pem(row["pem"])
        else:
            self.key = Vapid()
            self.key.generate_keys()
            with self.db:
                self.db.execute("INSERT INTO plan_push_key VALUES (1,?)", (self.key.private_pem(),))
        raw = self.key.public_key.public_bytes(Encoding.X962, PublicFormat.UncompressedPoint)
        self.public = base64.urlsafe_b64encode(raw).rstrip(b"=").decode()

    async def settings(self, request):
        user = self.plan.identity(request)
        session = user["token"]
        if request.method == "PUT":
            self.plan.gateway.spend("plan-push:" + session, 30, 60)
            data = await object_body(request)
            endpoint = data.get("endpoint")
            language = data.get("language")
            if not isinstance(endpoint, str) or language not in ("id", "en"):
                raise web.HTTPBadRequest()
            auth = key = None
            if self.plan.native(request):
                if not re.fullmatch(r"(?:Exponent|Expo)PushToken\[[A-Za-z0-9_-]{8,200}\]", endpoint):
                    raise web.HTTPBadRequest()
            else:
                auth, key = data.get("auth"), data.get("p256dh")
                if (not WEB_PUSH.fullmatch(endpoint) or not isinstance(auth, str) or not isinstance(key, str)
                        or not re.fullmatch("[A-Za-z0-9_-]{22}", auth)
                        or not re.fullmatch("[A-Za-z0-9_-]{87}", key)):
                    raise web.HTTPBadRequest()
                try:
                    WebPusher({"endpoint": endpoint, "keys": {"auth": auth, "p256dh": key}})
                except Exception:
                    raise web.HTTPBadRequest() from None
            self.plan.identity(request)
            with self.db:
                # One installation cannot keep receiving a previous user's files.
                self.db.execute("DELETE FROM plan_push_devices WHERE endpoint=? AND session<>?", (endpoint, session))
                self.db.execute("""INSERT INTO plan_push_devices VALUES (?,?,?,?,?)
                    ON CONFLICT(session) DO UPDATE SET endpoint=excluded.endpoint, auth=excluded.auth,
                    p256dh=excluded.p256dh, language=excluded.language""", (session, endpoint, auth, key, language))
        elif request.method == "DELETE":
            with self.db:
                self.db.execute("DELETE FROM plan_push_devices WHERE session=?", (session,))
        row = self.db.execute("SELECT language FROM plan_push_devices WHERE session=?", (session,)).fetchone()
        return web.json_response({"enabled": bool(row), "publicKey": self.public}, headers=NO_STORE)

    def confirmed(self, asset, now):
        # In the same transaction as the exact version's first positive receipt.
        if not self.db.execute("""UPDATE plan_push_sources SET confirmed=?
                WHERE version=? AND confirmed=0""", (now, asset["blob"])).rowcount:
            return
        count = self.db.execute("""INSERT INTO plan_push_queue(version, session, due)
            SELECT a.blob, p.session, ? FROM plan_assets a
            JOIN plan_push_sources src ON src.version=a.blob
            JOIN plan_devices d ON d.booth=a.booth AND d.revoked=0
            JOIN plan_push_devices p ON p.session=d.session
            JOIN plan_sessions s ON s.token=d.session AND s.church||':'||s.member=src.account
            JOIN pairings pair ON pair.account=src.account AND pair.booth=a.booth
            WHERE a.blob=? AND (s.expires=-1 OR s.expires>?)""", (now, asset["blob"], now)).rowcount
        if count:
            self.wake.set()

    async def deliver(self, http, row):
        booth, filename = row["booth_name"], row["name"]
        title = (f"{booth} selesai mengunduh berkas" if row["language"] == "id" else f"{booth} downloaded a file")
        message = {"title": title, "body": filename}
        endpoint = row["endpoint"]
        if row["auth"]:
            origin = urlsplit(endpoint)
            headers = self.key.sign({"aud": f"https://{origin.netloc}", "sub": self.plan.origin})
            headers.update({"Content-Encoding": "aes128gcm", "Content-Type": "application/octet-stream",
                            "TTL": "3600"})
            sender = WebPusher({"endpoint": endpoint, "keys": {"auth": row["auth"], "p256dh": row["p256dh"]}})
            body = sender.encode(json.dumps(message).encode())["body"]
            async with http.post(endpoint, headers=headers, data=body, allow_redirects=False) as res:
                return res.status
        headers = {}
        if token := os.environ.get("MP_PLAN_EXPO_ACCESS_TOKEN"):
            headers["Authorization"] = "Bearer " + token
        payload = {**message, "to": endpoint, "channelId": CHANNEL, "ttl": 3600}
        async with http.post(EXPO, headers=headers, json=payload, allow_redirects=False) as res:
            if res.status != 200:
                return res.status
            ticket = (await res.json())["data"]
            if isinstance(ticket, list):
                ticket = ticket[0]
            if ticket.get("status") == "ok":
                return 200
            return 410 if ticket.get("details", {}).get("error") == "DeviceNotRegistered" else 503

    async def run(self):
        async with ClientSession(timeout=ClientTimeout(total=10), trust_env=False) as http:
            while True:
                self.wake.clear()
                now = int(time.time())
                # Revalidate pairing, permission, session and asset immediately before each send.
                row = self.db.execute("""SELECT q.*, p.endpoint, p.auth, p.p256dh, p.language, a.name,
                    COALESCE(NULLIF(pair.alias,''),b.name) AS booth_name,
                    (b.enabled AND d.revoked=0 AND pair.account=src.account AND
                     (s.expires=-1 OR s.expires>?) AND src.confirmed>?) AS allowed
                    FROM plan_push_queue q
                    JOIN plan_push_devices p ON p.session=q.session
                    JOIN plan_sessions s ON s.token=p.session
                    JOIN plan_push_sources src ON src.version=q.version
                    JOIN plan_assets a ON a.blob=q.version
                    JOIN booths b ON b.id=a.booth
                    LEFT JOIN plan_devices d ON d.session=p.session AND d.booth=a.booth
                    LEFT JOIN pairings pair ON pair.booth=a.booth AND pair.account=s.church||':'||s.member
                    ORDER BY q.due LIMIT 1""", (now, now - 3600)).fetchone()
                if not row or row["due"] > now:
                    with suppress(TimeoutError):
                        await asyncio.wait_for(self.wake.wait(), row["due"] - now if row else None)
                    continue
                try:
                    status = await self.deliver(http, row) if row["allowed"] else 204
                except Exception as exc:
                    logging.warning("myPlan push failed (%s)", type(exc).__name__)
                    status = 503
                with self.db:
                    key = row["version"], row["session"]
                    if status in (404, 410):
                        self.db.execute("DELETE FROM plan_push_devices WHERE session=? AND endpoint=?",
                                        (row["session"], row["endpoint"]))
                    if (status == 429 or status >= 500) and row["attempts"] < 4:
                        self.db.execute("""UPDATE plan_push_queue SET attempts=attempts+1, due=?
                            WHERE version=? AND session=?""", (now + 15 * 3 ** row["attempts"], *key))
                    else:
                        self.db.execute("DELETE FROM plan_push_queue WHERE version=? AND session=?", key)

    async def context(self, app):
        task = asyncio.create_task(self.run())
        try:
            yield
        finally:
            task.cancel()
            with suppress(asyncio.CancelledError):
                await task

    def routes(self, app):
        app.cleanup_ctx.append(self.context)
        for method in ("GET", "PUT", "DELETE"):
            app.router.add_route(method, "/plan/api/me/notifications", self.settings)
