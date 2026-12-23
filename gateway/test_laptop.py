import asyncio
import base64
import hashlib
import hmac
import secrets
import time
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from aiohttp.test_utils import TestClient, TestServer

from access import Gateway
from laptop import OFFERS, Laptop

OFFER = "v=0\r\no=- 1 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n"
HOST = {"Host": "presenter.gkbj.org"}
PAGE = "share-7f3a9c"


class LaptopTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        (Path(directory.name) / "index.html").write_text("fixture for myPresenter Web")
        self.gateway = Gateway(":memory:", secrets.token_urlsafe(33), secrets.token_urlsafe(33), "https://presenter.gkbj.org")
        self.client = TestClient(TestServer(self.gateway.app(directory.name)))
        await self.client.start_server()
        self.agents = {}

    async def asyncTearDown(self):
        await self.client.close()
        self.gateway.db.close()

    async def booth(self, ident="SAMPLEACCESS123", **profile):
        agent = self.agents.setdefault(ident, secrets.token_urlsafe(33))
        ws = await self.client.ws_connect(f"/agent/control/{ident}", headers={
            "Authorization": f"Bearer {agent}", "X-Booth-Enrollment": self.gateway.enrollment})
        await self.profile(ws, **profile)
        return ws

    async def profile(self, ws, **profile):
        await ws.send_json({"name": "Main Hall", "passcode": "05315320", "enabled": True,
                            "planFeatures": ["canva", "laptop"], "frameRate": "59.94", **profile})
        self.assertEqual((await ws.receive_json(timeout=2))["event"], "state")

    async def code(self, ws):
        await ws.send_json({"event": "laptop_code"})
        reply = await ws.receive_json(timeout=2)
        self.assertEqual(reply["event"], "laptop_code")
        self.assertRegex(reply["code"], r"^[0-9]{4}$")
        return reply["code"]

    async def silent(self, ws):
        with self.assertRaises(TimeoutError):
            await ws.receive_json(timeout=0.2)

    def offer(self, code, body=None):
        return asyncio.create_task(self.client.post(f"/laptop/api/{code}", json={"sdp": OFFER, "laptop": PAGE} if body is None else body))

    async def test_page_is_served_beside_the_web_bundle(self):
        for path in ("/laptop", "/laptop?code=4821"):
            async with self.client.get(path, headers=HOST) as page:
                source = await page.text()
                self.assertEqual(page.content_type, "text/html")
                self.assertIn('<script src="/laptop/laptop.js"></script>', source)
                self.assertNotIn("<script>", source)
                self.assertIn("script-src 'self'", page.headers["Content-Security-Policy"])
        async with self.client.get("/laptop/laptop.js", headers=HOST) as script:
            self.assertEqual(script.content_type, "text/javascript")
            self.assertIn("getDisplayMedia", await script.text())
        self.assertEqual((await self.client.get("/laptop", headers={"Host": "plan.gkbj.org"})).status, 404)

    async def test_code_is_kept_across_reconnects_and_unique_per_booth(self):
        ws = await self.booth()
        code = await self.code(ws)
        self.assertEqual(await self.code(ws), code)
        await ws.close()
        while "SAMPLEACCESS123" in self.gateway.controls:
            await asyncio.sleep(0.01)
        ws = await self.booth()
        self.assertEqual(await self.code(ws), code)
        # A gateway that restarts reads the same code, so the speaker's page finds the booth again.
        self.assertEqual(Laptop(self.gateway).code("SAMPLEACCESS123"), code)
        other = await self.booth("OTHERACCESS456")
        self.assertNotEqual(await self.code(other), code)
        await self.profile(other, enabled=False)
        await other.send_json({"event": "laptop_code"})
        await self.silent(other)

    async def test_lookup_names_the_booth_and_its_frame_rate(self):
        ws = await self.booth()
        code = await self.code(ws)
        async with self.client.get(f"/laptop/api/{code}") as reply:
            self.assertEqual(reply.status, 200)
            self.assertEqual(reply.headers["Cache-Control"], "no-store")
            self.assertEqual(await reply.json(), {"booth": "Main Hall", "fps": 59.94, "ice": []})
            self.assertNotIn("SAMPLEACCESS123", await reply.text())
        other = await self.booth("OTHERACCESS456", name="Chapel", frameRate=None)
        chapel = await self.code(other)
        async with self.client.get(f"/laptop/api/{chapel}") as reply:
            self.assertEqual(await reply.json(), {"booth": "Chapel", "fps": 30, "ice": []})
        unknown = next(c for c in map("{:04d}".format, range(10000)) if c not in (code, chapel))
        self.assertEqual((await self.client.get(f"/laptop/api/{unknown}")).status, 404)
        self.assertEqual((await self.offer(unknown)).status, 404)
        await ws.close()
        while "SAMPLEACCESS123" in self.gateway.controls:
            await asyncio.sleep(0.01)
        self.assertEqual((await self.client.get(f"/laptop/api/{code}")).status, 503)
        self.assertEqual((await self.offer(code)).status, 503)

    async def test_only_a_booth_with_the_laptop_feature_gets_an_offer(self):
        ws = await self.booth()
        code = await self.code(ws)
        for profile in ({"planFeatures": ["canva"]}, {"planFeatures": None}, {"enabled": False}):
            await self.profile(ws, **profile)
            self.assertEqual((await self.client.get(f"/laptop/api/{code}")).status, 503)
            self.assertEqual((await self.offer(code)).status, 503)
            await self.silent(ws)

    async def test_offer_goes_to_the_booth_and_its_answer_comes_back(self):
        ws = await self.booth()
        code = await self.code(ws)
        # An answer is larger than the 4 KiB that was enough for every other booth message.
        answer = "v=0\r\n" + "a=candidate:1 1 udp 2130706431 192.168.1.20 50000 typ host\r\n" * 140
        for reply, status, body in (({"sdp": answer}, 200, {"sdp": answer}), ({"error": "busy"}, 409, {"error": "busy"}),
                                    ({"error": "ended"}, 410, {"error": "ended"}), ({"error": "off"}, 503, None),
                                    ({"error": "bad"}, 400, None)):
            pending = self.offer(code)
            offer = await ws.receive_json(timeout=2)
            self.assertEqual(offer, {"event": "laptop_offer", "id": offer["id"], "sdp": OFFER, "laptop": PAGE})
            self.assertRegex(offer["id"], r"^[A-Za-z0-9_-]{22}$")
            await ws.send_json({"event": "laptop_answer", "id": offer["id"], **reply})
            response = await asyncio.wait_for(pending, 2)
            self.assertEqual(response.status, status)
            if body:
                self.assertEqual(await response.json(), body)
        self.assertFalse(self.gateway.laptop.waiting)

    async def test_answer_from_another_booth_is_ignored(self):
        ws, other = await self.booth(), await self.booth("OTHERACCESS456")
        pending = self.offer(await self.code(ws))
        offer = await ws.receive_json(timeout=2)
        await other.send_json({"event": "laptop_answer", "id": offer["id"], "sdp": "v=0\r\ns=other\r\n"})
        await other.send_json({"event": "laptop_answer", "id": ["not", "a", "string"], "error": "busy"})
        await self.profile(other)  # The odd answers did not close the other booth's connection.
        await ws.send_json({"event": "laptop_answer", "id": offer["id"], "sdp": "v=0\r\ns=main\r\n"})
        self.assertEqual(await (await asyncio.wait_for(pending, 2)).json(), {"sdp": "v=0\r\ns=main\r\n"})

    async def test_no_answer_in_time_is_a_gateway_timeout(self):
        ws = await self.booth()
        code = await self.code(ws)
        with mock.patch("laptop.ANSWER_SECONDS", 0.2):
            pending = self.offer(code)
            offer = await ws.receive_json(timeout=2)
            self.assertEqual((await asyncio.wait_for(pending, 2)).status, 504)
        await ws.send_json({"event": "laptop_answer", "id": offer["id"], "sdp": "v=0\r\n"})  # Too late: ignored.
        await self.profile(ws)
        self.assertFalse(self.gateway.laptop.waiting)

    async def test_bad_offers_are_refused_before_the_booth(self):
        ws = await self.booth()
        code = await self.code(ws)
        for body in ([OFFER], {}, {"sdp": 1}, {"sdp": "o=- 1 2 IN IP4 127.0.0.1"}, {"sdp": "v=0" + "a" * 16 * 1024},
                     {"sdp": OFFER + "s=Kebaktian\u00a0Umum\r\n"}, {"sdp": OFFER}, {"sdp": OFFER, "laptop": "short"},
                     {"sdp": OFFER, "laptop": "share 7f3a9c"}, {"sdp": OFFER, "laptop": "s" * 65}, {"sdp": OFFER, "laptop": 7}):
            self.assertEqual((await self.offer(code, body)).status, 400)
        response = await self.client.post(f"/laptop/api/{code}", data=b"v=0", headers={"Content-Type": "application/json"})
        self.assertEqual(response.status, 400)
        await self.silent(ws)

    async def test_wrong_codes_count_toward_the_limit(self):
        ws = await self.booth()
        code = await self.code(ws)
        unknown = next(c for c in map("{:04d}".format, range(10000)) if c != code)
        for _ in range(30):
            self.assertEqual((await self.client.get(f"/laptop/api/{unknown}")).status, 404)
        self.assertEqual((await self.client.get(f"/laptop/api/{code}")).status, 429)
        for _ in range(OFFERS):
            self.assertEqual((await self.offer(unknown)).status, 404)
        self.assertEqual((await self.offer(code)).status, 429)
        await self.silent(ws)

    async def test_the_page_gets_a_login_for_each_turn_server_and_the_booth_their_addresses(self):
        laptop = self.gateway.laptop
        ours = ["turn:203.0.113.7:3478?transport=udp", "turn:203.0.113.7:3478?transport=tcp"]
        spare = ["turn:turn.example.org:3478?transport=udp", "turns:turn.example.org:443?transport=tcp"]
        laptop.servers = [(b"turn secret", ours), (b"spare secret", spare)]
        ws = await self.booth()
        code = await self.code(ws)

        def login(ice, urls, secret):
            self.assertEqual(ice["urls"], urls)
            expiry, name = ice["username"].split(":")
            self.assertEqual(name, "laptop")
            self.assertAlmostEqual(int(expiry), time.time() + 24 * 3600, delta=5)
            signed = hmac.new(secret, ice["username"].encode(), hashlib.sha1).digest()
            self.assertEqual(ice["credential"], base64.b64encode(signed).decode())

        first, second = (await (await self.client.get(f"/laptop/api/{code}")).json())["ice"]
        login(first, ours, b"turn secret")
        login(second, spare, b"spare secret")
        pending = self.offer(code)
        offer = await ws.receive_json(timeout=2)
        self.assertEqual((offer["laptop"], offer["sdp"]), (PAGE, OFFER))
        self.assertEqual(offer["turn"], {"urls": ours + spare})
        await ws.send_json({"event": "laptop_answer", "id": offer["id"], "sdp": "v=0\r\n"})
        self.assertEqual((await asyncio.wait_for(pending, 2)).status, 200)


if __name__ == "__main__":
    unittest.main()
