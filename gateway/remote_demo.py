"""Self-service Remote demos. Never connect a demo socket to a real booth."""
import asyncio
import hashlib
import json
import secrets
import tempfile
import time
from contextlib import AsyncExitStack, asynccontextmanager
from pathlib import Path
from urllib.parse import urlsplit

from aiohttp import web, WSMsgType

LIVE, PREPARE = "d247", "d248"
CODES = (LIVE, PREPARE)
SLIDES = tuple(path.read_bytes() for path in sorted(Path(__file__).with_name("demo-slides").glob("*.jpg")))
ALBUM = hashlib.sha256(b"".join(SLIDES)).hexdigest()[:32]
INTRO = 10
TTL = 3600


def event(code):
    names = ["Welcome", "Opening prayer", "Praise & worship", "Message", "Offering", "Closing prayer"]
    return {"code": code, "name": "Sunday gathering" if code == LIVE else "Speaker workshop",
            "booth": "Demo Hall", "date": "", "start": None, "finished": False, "locked": code == LIVE,
            "segments": [{"name": name, "mine": i == 3} for i, name in enumerate(names)]}


class Demos:
    def __init__(self, speakers):
        self.owner = speakers
        remote = speakers.gateway.remote
        # Already issued codes always take precedence, even for an offline booth.
        self.codes = {c for c in CODES if not remote.persistent(c) and not speakers.is_invitation(c)}
        self.sessions = {}

    def events(self, device):
        return [event(c) for c in CODES if (device, c) in self.sessions]

    async def remove(self, key):
        session = self.sessions.pop(key, None)
        if session:
            for socket in list(session["sockets"]):
                await socket.close(code=1008)
            async with session["lock"]:
                await session["resources"].aclose()

    async def context(self, app):
        async def reap():
            while True:
                await asyncio.sleep(60)
                for key, session in list(self.sessions.items()):
                    if session["until"] <= time.monotonic():
                        await self.remove(key)
        task = asyncio.create_task(reap())
        try:
            yield
        finally:
            task.cancel()
            await asyncio.gather(task, return_exceptions=True)
            for key in list(self.sessions):
                await self.remove(key)

    def join(self, device, code):
        key = device, code
        if key not in self.sessions:
            if len(self.sessions) >= 48:
                raise web.HTTPServiceUnavailable(headers={"Retry-After": "60"})
            self.sessions[key] = {"sockets": set(), "lock": asyncio.Lock(), "resources": AsyncExitStack()}
        self.sessions[key]["until"] = time.monotonic() + TTL
        return event(code)

    async def workspace(self, request, stack):
        # Reuse normal presentation validation, scanning and rehearsal. No parent
        # database, booth credentials, asset directory or public attachment URLs.
        from access import Gateway
        from myplan import MyPlan
        parent = self.owner.gateway
        root = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix="speaker-demo-")))
        gateway = Gateway(root / "demo.db", secrets.token_urlsafe(32), secrets.token_urlsafe(32),
                          parent.origin, trusted_proxy=parent.trusted_proxy)
        stack.callback(gateway.db.close)
        plan = MyPlan(gateway, self.owner.plan.origin, self.owner.plan.faithflow, self.owner.plan.church,
                      asset_root=root / "files")
        plan.assets.store_limit = 64 * 1024 * 1024
        gateway.plan = plan
        booth = "DEMO"
        doc = {"id":"workshop", "name":"Speaker workshop", "revision":"1", "segments":[
            {"id":"talk", "name":"Message", "items":[{"id":"talk", "libraryCategory":"PPT"}]}]}
        with plan.db:
            plan.db.execute("INSERT INTO booths VALUES (?,?,?,?,?,?)", (booth, "", "", "Demo Hall", 1, 1))
            plan.db.execute("INSERT INTO plan_snapshots VALUES (?,?,?)", (booth, json.dumps({"rundowns":[doc]}), 1))
            plan.db.execute("INSERT INTO plan_speakers(code,booth,document,item) VALUES (?,?,?,?)",
                            (PREPARE, booth, "workshop", "talk"))
            plan.db.execute("INSERT INTO speaker_devices VALUES (?,?)", (plan.speakers.device(request), PREPARE))
        await stack.enter_async_context(asynccontextmanager(plan.rehearsal.context)(None))
        stack.push_async_callback(plan.preparation.close, None)
        stack.push_async_callback(plan.speakers.stop, None)
        return plan.speakers

    async def material(self, request, action):
        code = request.match_info["code"]
        session = self.sessions.get((self.owner.device(request), code))
        if not session or request.host.lower() != urlsplit(self.owner.gateway.origin).netloc.lower():
            raise web.HTTPNotFound()
        if code == LIVE:
            if action == "status":
                return web.json_response({"locked":True, "files":[]}, headers={"Cache-Control":"no-store"})
            raise web.HTTPConflict()
        if request.method == "POST":
            self.owner.gateway.check_origin(request)
            self.owner.gateway.spend("demo-write:" + self.owner.gateway.client(request)[1], 30, 600)
        async with session["lock"]:
            if session is not self.sessions.get((self.owner.device(request), code)):
                raise web.HTTPNotFound()
            if "speaker" not in session:
                async with AsyncExitStack() as resources:
                    session["speaker"] = await self.workspace(request, resources)
                    session["resources"] = resources.pop_all()
            return await getattr(session["speaker"], action)(request)

    async def follow(self, ws, device, code):
        session = self.sessions.get((device, code))
        if not session:
            await ws.close(code=1008)
            return ws
        session["sockets"].add(ws)
        try:
            if code == PREPARE:
                await ws.send_json({"standby":True, "locked":False})
                while not ws.closed:
                    try:
                        if (await ws.receive(timeout=3)).type != WSMsgType.TEXT:
                            break
                    except TimeoutError:
                        await ws.send_json({"pulse":True,"watch":True})
                return ws
            segments = event(LIVE)["segments"]
            for segment in segments[:2]:
                segment["done"] = True
            start = time.monotonic()
            page = seq = 1
            last = None
            while not ws.closed:
                elapsed = int(time.monotonic() - start)
                if elapsed != last:
                    if elapsed < INTRO:
                        number = 4 if elapsed < INTRO / 2 else 5
                        await ws.send_json({"standby":True, "locked":True, "getReady":True,
                            "current":2, "segments":segments, "segmentElapsed":603 + elapsed, "before":0,
                            "progress":{"kind":"song", "number":number, "total":5,
                                        "title":"Amazing Grace" if number == 4 else "Be Thou My Vision"}})
                    else:
                        await ws.send_json({"timer":[1200 - (elapsed - INTRO), True]})
                    last = elapsed
                if elapsed >= INTRO and seq != ws.get("sent"):
                    await ws.send_json({"seq":seq, "page":page, "pages":len(SLIDES), "prev":page > 1,
                        "next":page < len(SLIDES), "album":ALBUM, "step":page - 1,
                        "labels":" ".join(str(i+1) for i in range(len(SLIDES))),
                        **({"after":page} if page < len(SLIDES) else {})})
                    ws["sent"] = seq
                try:
                    msg = await ws.receive(timeout=1)
                except TimeoutError:
                    continue
                if msg.type != WSMsgType.TEXT:
                    break
                if elapsed >= INTRO:
                    delta = {f"next {seq}":1, f"prev {seq}":-1}.get(msg.data)
                    if delta and 1 <= page + delta <= len(SLIDES):
                        page += delta
                        seq += 1
        finally:
            session["sockets"].discard(ws)
        return ws
