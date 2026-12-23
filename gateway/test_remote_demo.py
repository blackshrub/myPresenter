import asyncio
import secrets
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from aiohttp import CookieJar
from aiohttp.test_utils import TestClient, TestServer

from access import Gateway
from myplan import MyPlan
from remote_demo import LIVE, PREPARE, SLIDES


class DemoTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = "http://127.0.0.1"
        self.gateway = Gateway(Path(tmp.name) / "db", secrets.token_hex(32), secrets.token_hex(32), base)
        self.addCleanup(self.gateway.db.close)
        self.plan = MyPlan(self.gateway, base, base+"/api", "gkbj")
        self.client = TestClient(TestServer(self.gateway.app(plan=self.plan)), cookie_jar=CookieJar(unsafe=True))
        await self.client.start_server()
        self.addAsyncCleanup(self.client.close)
        self.gateway.origin = self.plan.origin = str(self.client.make_url("/")).rstrip("/")
        self.one, self.two = [dict(Origin=self.gateway.origin, Authorization="Bearer "+secrets.token_hex(32))
                              for _ in range(2)]

    async def pair(self, code, headers):
        resp = await self.client.post("/remote/speaker/"+code+"/device", headers=headers)
        self.assertEqual(resp.status, 200, await resp.text())
        self.assertEqual((await resp.json())["code"], code)

    async def socket(self, headers):
        ws = await self.client.ws_connect("/remote/step?pulse=1&watch=1", headers=headers)
        self.addAsyncCleanup(ws.close)
        await ws.send_str(LIVE + " " + secrets.token_hex(16))
        self.assertTrue((await ws.receive_json(timeout=3))["pulse"])
        return ws

    async def test_live_requires_pairing_and_never_controls_a_booth(self):
        with patch("slide_remote.secrets.randbelow", return_value=3247):
            self.assertEqual(self.gateway.remote.available(), "d249")
        ws = await self.socket(self.two)
        self.assertEqual((await ws.receive(timeout=3)).data,1008)
        await self.pair(LIVE,self.one)
        await self.pair(LIVE,self.two)
        with patch("remote_demo.INTRO",1):
            first, second = await self.socket(self.one), await self.socket(self.two)
            for ws in [first, second]:
                self.assertTrue((await ws.receive_json(timeout=3))["standby"])
                self.assertTrue((await ws.receive_json(timeout=3))["timer"][1])
                page = await ws.receive_json(timeout=3)
                self.assertEqual(page["page"], 1)
            image = await self.client.get("/remote/slides/"+page["album"]+"/0")
            self.assertEqual(await image.read(),SLIDES[0])
            await first.send_str("next 1")
            self.assertEqual((await first.receive_json(timeout=3))["page"],2)
            await first.send_str("prev 2")
            self.assertEqual((await first.receive_json(timeout=3))["page"],1)
            await second.send_str("next 1")
            self.assertEqual((await second.receive_json(timeout=3))["page"],2)
        self.assertEqual(self.gateway.controls, {})
        self.assertEqual(self.gateway.remote.rooms, {})

    async def test_private_rehearsal_and_removal(self):
        path = "/remote/speaker/" + PREPARE
        await self.pair(PREPARE,self.one)
        self.assertEqual((await self.client.get(path,headers=self.two)).status,404)
        await self.pair(PREPARE,self.two)
        one = await self.client.get(path,headers=self.one)
        self.assertEqual(one.status,200,await one.text())
        session = next(iter(self.plan.speakers.demo.sessions.values()))
        root = session["speaker"].plan.assets.root
        self.assertNotEqual(root,self.plan.assets.root)
        upload = await self.client.post(path+"/file",data=SLIDES[0],headers=self.one|{"X-File-Name":"test.jpg"})
        self.assertEqual(upload.status,201,await upload.text())
        for _ in range(100):
            item = (await (await self.client.get(path,headers=self.one)).json())["files"][0]
            if item["check"]["state"] != "checking":
                break
            await asyncio.sleep(.1)
        self.assertEqual(item["check"]["state"],"ok")
        asset = path + "/" + item["version"] + "/1"
        self.assertEqual((await self.client.get(asset,headers=self.one)).status,200)
        self.assertEqual((await (await self.client.get(path,headers=self.two)).json())["files"],[])
        self.assertEqual((await self.client.get(asset,headers=self.two)).status,404)
        self.assertEqual((await self.client.delete(path+"/device",headers=self.one)).status,200)
        self.assertFalse(root.exists())
        self.assertEqual((await self.client.get(path,headers=self.one)).status,404)
        for table in ("plan_assets","plan_snapshots","plan_speakers","speaker_devices","booths"):
            self.assertEqual(self.gateway.db.execute("select count(*) from "+table).fetchone()[0],0)

    async def test_web_cookie_can_rejoin_and_does_not_replace_normal_invitations(self):
        origin = {"Origin":self.gateway.origin}
        await self.pair(LIVE,origin)
        await self.pair(PREPARE,origin)
        entries = await (await self.client.get("/remote/speaker/events")).json()
        self.assertEqual([e["code"] for e in entries], [LIVE, PREPARE])
        status = await self.client.get("/remote/speaker/"+PREPARE, headers=origin)
        self.assertEqual(status.status, 200)
        await self.client.delete("/remote/speaker/"+LIVE+"/device", headers=origin)
        await self.pair(LIVE,origin)
        entries = await (await self.client.get("/remote/speaker/events")).json()
        self.assertEqual(len(entries), 2)

    async def test_previously_allocated_codes_win(self):
        from remote_demo import Demos
        self.plan.speakers.demo = None
        self.gateway.db.execute("INSERT INTO canva_remotes VALUES(?,?,?)", ("OTHER", "a"*64, LIVE))
        self.assertNotIn(LIVE, Demos(self.plan.speakers).codes)
