"""Short-lived Get ready alerts for paired native devices."""
import asyncio
import hashlib
import logging
import re
from urllib.parse import urlsplit

from aiohttp import ClientError, ClientSession, ClientTimeout, web

from access import object_body
from plan_assets import NO_STORE


class ReadyPush:
    def __init__(self, speakers):
        self.speakers = speakers
        self.db = speakers.db
        self.tasks = set()
        self.db.execute("""CREATE TABLE IF NOT EXISTS speaker_push (
            device TEXT PRIMARY KEY, token TEXT UNIQUE NOT NULL,
            language TEXT NOT NULL, last TEXT NOT NULL DEFAULT '')""")

    def paired(self, device):
        return self.db.execute("""SELECT 1 FROM speaker_devices WHERE device=?
            UNION ALL SELECT 1 FROM presentation_devices WHERE device=? LIMIT 1""", (device, device)).fetchone()

    def forget(self, device):
        if not self.paired(device):
            self.db.execute("DELETE FROM speaker_push WHERE device=?", (device,))

    async def register(self, request):
        gateway = self.speakers.gateway
        if request.host.lower() != urlsplit(gateway.origin).netloc.lower():
            raise web.HTTPNotFound()
        gateway.check_origin(request)
        if "Authorization" not in request.headers:
            raise web.HTTPUnauthorized()
        device = self.speakers.device(request)
        if not self.paired(device):
            raise web.HTTPForbidden()
        gateway.spend("speaker-push:" + device, 60, 60)
        data = await object_body(request)
        token, language = data.get("token"), data.get("language")
        if ("token" not in data or language not in ("id", "en") or
                token is not None and (not isinstance(token, str) or not re.fullmatch(
                    r"Expo(?:nent)?PushToken\[[A-Za-z0-9_-]{12,200}\]", token))):
            raise web.HTTPBadRequest()
        with self.db:
            if token is None:
                self.db.execute("DELETE FROM speaker_push WHERE device=?", (device,))
            else:
                if not self.paired(device):
                    raise web.HTTPForbidden()
                if self.db.execute("SELECT 1 FROM speaker_push WHERE token=? AND device!=?", (token, device)).fetchone():
                    raise web.HTTPConflict()
                self.db.execute("""INSERT INTO speaker_push(device,token,language) VALUES(?,?,?)
                    ON CONFLICT(device) DO UPDATE SET token=excluded.token, language=excluded.language
                    WHERE token!=excluded.token OR language!=excluded.language""", (device,token,language))
        return web.json_response({"registered":token is not None},headers=NO_STORE)

    def cue(self, booth, sample):
        # Resolve recipients from current pairings, never from an old list of invitations.
        rows = self.db.execute("""SELECT p.*, s.booth, s.document, s.item FROM speaker_push p
            JOIN speaker_devices d USING(device) JOIN plan_speakers s USING(code)
            JOIN booths b ON b.id=s.booth WHERE s.booth=? AND s.document=? AND b.enabled=1
            UNION SELECT p.*, r.booth, d.document, d.item FROM speaker_push p
            JOIN presentation_devices d USING(device) JOIN canva_remotes r USING(code)
            JOIN booths b ON b.id=r.booth WHERE r.booth=? AND d.document=? AND b.enabled=1""",
            (booth, sample["document"]) * 2).fetchall()
        recipients = {}
        for row in rows:
            key = (booth, sample["document"], sample["run"], row["item"])
            stamp = hashlib.sha256(repr(key).encode()).hexdigest()
            if row["last"] != stamp and self.speakers.standby(row).get("getReady"):
                recipients[row["device"]] = (row, stamp)
        if not recipients:
            return
        with self.db:
            for device, (_, stamp) in recipients.items():
                self.db.execute("UPDATE speaker_push SET last=? WHERE device=?", (stamp,device))
        task = asyncio.create_task(self.deliver(list(recipients.values())))
        self.tasks.add(task)
        task.add_done_callback(self.tasks.discard)

    @staticmethod
    def message(row):
        english = row["language"] == "en"
        return {"to": row["token"], "title": "Get ready" if english else "Bersiaplah",
                "body": "Your turn is coming up." if english else "Giliran Anda segera tiba.",
                "ttl": 30, "priority": "high", "sound": "default", "channelId": "get-ready"}

    @staticmethod
    async def request(route, payload):
        async with ClientSession(timeout=ClientTimeout(total=8)) as session:
            async with session.post("https://exp.host/--/api/v2/push/" + route,
                                    json=payload, allow_redirects=False) as response:
                response.raise_for_status()
                return (await response.json())["data"]

    def result(self, result, row):
        if result.get("status") == "ok":
            return result.get("id")
        if result.get("details", {}).get("error") == "DeviceNotRegistered":
            with self.db:
                self.db.execute("DELETE FROM speaker_push WHERE device=? AND token=?", (row["device"],row["token"]))
        else:
            logging.warning("Remote push rejected by provider")

    async def deliver(self, recipients):
        receipts = {}
        try:
            for start in range(0, len(recipients), 100):
                rows = [r for r, stamp in recipients[start:start+100]
                        if self.db.execute("SELECT 1 FROM speaker_push WHERE device=? AND token=? AND last=?",
                            (r["device"], r["token"], stamp)).fetchone()
                        and self.paired(r["device"]) and self.speakers.standby(r).get("getReady")]
                if not rows:
                    continue
                tickets = await self.request("send", [self.message(r) for r in rows])
                for ticket, row in zip(tickets, rows, strict=True):
                    if receipt := self.result(ticket, row):
                        receipts[receipt] = row
            if receipts:
                await asyncio.sleep(900)
                for start in range(0, len(receipts), 1000):
                    ids = list(receipts)[start:start+1000]
                    results = await self.request("getReceipts", {"ids": ids})
                    for key in ids:
                        if key in results:
                            self.result(results[key], receipts[key])
        except (ClientError, TimeoutError, ValueError, KeyError, TypeError, AttributeError):
            # An ambiguous send must not generate a duplicate or a late alert.
            logging.warning("Remote push delivery could not be confirmed")

    async def stop(self):
        for task in self.tasks:
            task.cancel()
        await asyncio.gather(*self.tasks, return_exceptions=True)
