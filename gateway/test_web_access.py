import asyncio
import hashlib
import json
import secrets
import tempfile
import unittest
from pathlib import Path
from unittest.mock import AsyncMock, patch

from aiohttp import WSMsgType, web
from aiohttp.test_utils import TestClient, TestServer, make_mocked_request

from access import COOKIE, SESSION_SECONDS, Gateway


async def other_site(request):
    return web.Response(text="other site")


class WebAccessTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        bundle = Path(directory.name)
        (bundle / "index.html").write_text("fixture for myPresenter Web")
        (bundle / "flutter_bootstrap.js").write_text("// fixture")
        enrollment, self.agent = (secrets.token_urlsafe(33) for _ in range(2))
        self.gateway = Gateway(":memory:", secrets.token_urlsafe(33), enrollment, "https://presenter.gkbj.org")
        self.app = self.gateway.app(bundle)
        self.app.router.add_get("/", other_site)
        self.client = TestClient(TestServer(self.app))
        await self.client.start_server()
        self.booth = "SAMPLEACCESS123"
        self.profile = {"name": "Test booth", "passcode": "05315320", "enabled": True}
        self.upload_path = "/access/documents/rundown/items/announcement/attachments"

    async def asyncTearDown(self):
        await self.client.close()
        self.gateway.db.close()

    async def test_remote_runs_under_the_site_same_origin_script_policy(self):
        host = {"Host": "presenter.gkbj.org"}
        async with self.client.get("/a123", headers=host) as page:
            source = await page.text()
            self.assertIn('src="/remote/controller.js"', source)
            self.assertNotIn("<script>", source)
            self.assertIn("script-src 'self'", page.headers["Content-Security-Policy"])
        async with self.client.get("/remote/controller.js", headers=host) as script:
            self.assertEqual(script.content_type, "text/javascript")
            self.assertIn("new WebSocket", await script.text())
        async with self.client.get("/remote/qr.js", headers=host) as qr:
            self.assertEqual(qr.content_type, "text/javascript")
            self.assertIn("export default", await qr.text())
        async with self.client.get("/remote/qr.js", headers={"Host":"plan.gkbj.org"}) as other:
            self.assertEqual(other.status, 404)
        async with self.client.get("/remote/controller.js", headers={"Host":"plan.gkbj.org"}) as other:
            self.assertEqual(other.status, 404)

    async def test_remote_revalidates_scripts_by_content_on_the_presenter_host_only(self):
        headers = {"Host": "presenter.gkbj.org"}
        for path in ("/remote/controller.js", "/remote/qr.js"):
            async with self.client.get(path, headers=headers) as script:
                self.assertEqual(script.status, 200)
                self.assertTrue(await script.read())
                headers["If-None-Match"] = script.headers["ETag"]
            async with self.client.get(path, headers=headers) as cached:
                self.assertEqual(cached.status, 304)
                self.assertEqual(cached.headers["Cache-Control"], "no-cache")
                self.assertEqual(await cached.read(), b"")
            async with self.client.get(path, headers={**headers, "Host": "plan.gkbj.org"}) as other:
                self.assertEqual(other.status, 404)

    async def set_profile(self, epoch=None):
        await self.native.send_json({**self.profile, "browserControl": epoch is not None, "controlEpoch": epoch})
        reply = await self.native.receive_json(timeout=2)
        self.assertEqual(reply["event"], "state")

    async def connect(self, operate, status=204):
        async with self.client.post("/access/session", headers={"Origin": self.gateway.origin}, json={
            "accessId": self.booth, "passcode": self.profile["passcode"], "control": operate,
        }) as reply:
            self.assertEqual(reply.status, status)
            if status == 204:
                cookie = reply.cookies[COOKIE]
                self.assertTrue(cookie["httponly"] and cookie["secure"])
                self.assertEqual((cookie["path"], cookie["samesite"], int(cookie["max-age"])),
                                 ("/access/", "Strict", SESSION_SECONDS))
            return reply.cookies[COOKIE].value if status == 204 else None

    def browser(self, token):
        return {"Origin": self.gateway.origin, "Cookie": f"{COOKIE}={token}"}

    async def resume(self, token, valid=True, transferred=False):
        async with self.client.post("/access/resume", headers=self.browser(token)) as response:
            self.assertEqual(response.status, 200)
            self.assertEqual(response.headers["Cache-Control"], "no-store")
            self.assertEqual(await response.json(), {"authenticated": valid, **({"transferred": transferred} if valid else {})})

    async def register_booth(self, epoch):
        self.native = await self.client.ws_connect(f"/agent/control/{self.booth}", headers={
            "Authorization": f"Bearer {self.agent}", "X-Booth-Enrollment": self.gateway.enrollment,
        })
        await self.set_profile(epoch)

    async def test_canva_link_survives_restart_and_only_follows_its_live_design(self):
        from slide_remote import SlideRemote
        await self.register_booth(27)

        async def source(value):
            await self.native.send_json(dict(event="canva_code", source=value))
            result = await self.native.receive_json(timeout=2)
            self.assertEqual(result["source"], value)
            return result["code"]

        async def open_phone(code, *, pulse=False):
            url = "/remote/step?pulse=1" if pulse else "/remote/step"
            phone = await self.client.ws_connect(url, headers={"Origin": self.gateway.origin})
            await phone.send_str(code + " " + secrets.token_hex(16))
            if pulse:
                self.assertEqual(await phone.receive_json(timeout=2), {"pulse": True})
            return phone

        a, b, visit = (secrets.token_hex(32) for _ in range(3))
        code = await source(a)
        self.assertRegex(code, r"^[a-z][0-9]{3}$")
        self.assertNotEqual(code, await source(b))
        self.assertEqual(SlideRemote(self.gateway).assign(self.booth, a), code)
        self.assertEqual(await source(a), code)
        phone = await open_phone(code)
        self.assertEqual(await phone.receive_json(timeout=2), {"standby": True})
        await self.native.send_json(dict(event="phone", digest=secrets.token_hex(32), body="open " + b))
        await self.set_profile(27)
        self.assertFalse(self.gateway.remote.rooms[self.booth].viewers)
        await self.native.send_json(dict(event="phone", digest=visit, body="open " + a))
        self.assertEqual(await self.native.receive_json(timeout=2), dict(event="phone", digest=visit, body="join"))
        album = secrets.token_hex(16)
        position = dict(page=7, seq=1, step=6, after=7, album=album, labels=" ".join(map(str, range(1, 151))))
        await self.native.send_json(dict(event="phone", digest=visit, body=json.dumps(position)))
        self.assertEqual(await phone.receive_json(timeout=2), position)
        headers = {"Host": "presenter.gkbj.org"}
        route = "/remote/slides/" + album + "/6"
        self.assertEqual((await self.client.get("/agent/slide-images", headers={"Authorization": "Bearer " + album})).status, 403)
        uploads = await self.client.ws_connect("/agent/slide-images", headers={"Authorization": "Bearer " + visit})
        pending = asyncio.create_task(self.client.get(route, headers=headers))
        jpeg = b"\xff\xd8\xffsample\xff\xd9"
        await uploads.send_bytes(album.encode()+bytes([6])+jpeg)
        self.assertEqual(await uploads.receive_bytes(timeout=2), bytes([6]))
        response = await asyncio.wait_for(pending, 2)
        self.assertEqual(response.content_type, "image/jpeg")
        self.assertEqual(await response.read(), jpeg)
        self.assertIn("private", response.headers["Cache-Control"])
        self.assertEqual((await self.client.get(route + "00", headers=headers)).status, 404)
        # A new route must use updates from the booth, even during a gap with
        # no viewers. A second join would restart the stream and reset previews.
        async def watched():
            peer = await self.client.ws_connect("/remote/step?pulse=1&watch=1", headers={"Origin": self.gateway.origin})
            await peer.send_str(code + " " + secrets.token_hex(16))
            self.assertEqual(await peer.receive_json(timeout=2), {"pulse":True, "watch":True})
            return peer
        cell = await watched()
        self.assertEqual(await cell.receive_json(timeout=2), position)
        await phone.close()
        await cell.close()
        await self.set_profile(27)
        room = self.gateway.remote.rooms[self.booth]
        self.assertFalse(room.viewers)
        self.assertTrue(room.following)
        self.assertIsNone(room.grace)
        position["page"] = 6
        await self.native.send_json(dict(event="phone", digest=visit, body=json.dumps(position)))
        await self.set_profile(27)
        phone = await open_phone(code)
        self.assertEqual(await phone.receive_json(timeout=2), position)
        self.assertIsNone(room.grace)
        second = await open_phone(code, pulse=True)
        self.assertEqual((await second.receive_json(timeout=2))["page"], 6)
        await self.native.send_json(dict(event="phone", digest=visit, body="ping"))
        self.assertEqual((await self.native.receive_json(timeout=2))["body"], "pong")
        self.assertEqual(await second.receive_json(timeout=2), {"pulse": True})
        # The legacy phone must receive the next slide without a pulse in front of it.
        await second.send_str("next 1")
        self.assertEqual((await self.native.receive_json(timeout=2))["body"], "next 1")
        position.update(page=8, seq=2, album=secrets.token_hex(16))
        await self.native.send_json(dict(event="phone", digest=visit, body=json.dumps(position)))
        for viewer in (phone, second):
            self.assertEqual(await viewer.receive_json(timeout=2), position)
        self.assertEqual((await self.client.get(route, headers=headers)).status, 404)
        await uploads.close()
        await self.native.send_json(dict(event="phone", digest=visit, body="stop"))
        for peer in (phone, second):
            self.assertIn((await peer.receive(timeout=2)).type, (WSMsgType.CLOSED, WSMsgType.CLOSE))
        again = await open_phone(code)
        self.assertEqual(await again.receive_json(timeout=2), {"standby": True})
        await again.close()

    async def test_slide_remote_short_code_and_qr_open_one_device_and_rotate(self):
        await self.register_booth(27)
        code = self.gateway.remote.codes[self.booth]
        self.assertRegex(code, r"^[a-z][0-9]{3}$")
        page = await self.client.get("/" + code, headers={"Host": "presenter.gkbj.org"})
        self.assertEqual(page.status, 200)
        self.assertIn("myPresenter", await page.text())
        self.assertEqual(page.headers["Cache-Control"], "no-store")

        async def start(key):
            digest = hashlib.sha256(key.encode()).hexdigest()
            await self.native.send_json(dict(event="phone", digest=digest, body="open"))
            next_state = await self.native.receive_json(timeout=2)
            self.assertNotEqual(next_state["phoneCode"], self.gateway.remote.rooms[self.booth].code)
            return digest

        async def open_phone(key, device="a"):
            phone = await self.client.ws_connect("/remote/step", headers={"Origin": self.gateway.origin})
            await phone.send_str(key+" "+device*32)
            return phone

        async def ended(phone):
            self.assertIn((await phone.receive(timeout=2)).type, (WSMsgType.CLOSED, WSMsgType.CLOSE))

        secret = secrets.token_hex(12)
        digest = await start(secret)
        phone = await open_phone(code)
        self.assertEqual((await self.native.receive_json(timeout=2))["body"], "join")
        await ended(await open_phone(code, "b"))
        await self.native.send_json(dict(event="phone", digest=digest, body='{"page":2,"seq":1}'))
        self.assertEqual((await phone.receive_json(timeout=2))["page"], 2)
        await phone.send_str("next 7291075056339")
        await phone.send_str("next 1")
        self.assertEqual(await self.native.receive_json(timeout=2), dict(event="phone", digest=digest, body="next 1"))
        await phone.close()
        phone = await open_phone(code)
        self.assertEqual((await phone.receive_json(timeout=2))["seq"], 1)
        await self.native.send_json(dict(event="phone", digest=digest, body="stop"))
        await ended(phone)
        await ended(await open_phone(code))
        secret = secrets.token_hex(12)
        await start(secret)
        phone = await open_phone(secret)
        self.assertEqual((await self.native.receive_json(timeout=2))["body"], secret)
        await ended(await open_phone(secret, "b"))
        self.profile["enabled"] = False
        await self.set_profile()
        await ended(phone)
        self.assertFalse(self.gateway.remote.rooms)

    async def test_shutdown_closes_both_sides_without_revoking_browser_control(self):
        await self.register_booth(27)
        token = await self.connect(True)
        browser, target = await self.open_tunnel(token, 27)
        async with asyncio.timeout(3):
            _, *replies = await asyncio.gather(
                self.app.shutdown(), *(ws.receive() for ws in (browser, target, self.native)),
            )
        self.assertEqual([(r.type, r.data) for r in replies], [(WSMsgType.CLOSE, 1012)] * 3)
        row = self.gateway.db.execute("SELECT control_epoch, transferred FROM browser_sessions").fetchone()
        self.assertEqual(tuple(row), ("27", 0))

    async def test_local_operator_can_end_just_one_browser_without_sharing_a_session_key(self):
        await self.register_booth(29)
        first = await self.connect(True)
        browser, target = await self.open_tunnel(first, 29)
        device, = self.gateway.devices(self.booth)
        self.assertNotIn(first, repr(device))
        self.assertNotIn(next(iter(self.gateway.grants)), repr(device))
        second = await self.connect(False)
        url = f"/agent/devices/{self.booth}/" + device["id"]
        self.assertEqual((await self.client.delete(url, headers=self.browser(first))).status, 403)
        async with asyncio.timeout(4):
            reply, a, b = await asyncio.gather(
                self.client.delete(url, headers={"Authorization":f"Bearer {self.agent}"}),
                browser.receive(), target.receive())
        self.assertEqual(reply.status, 204)
        self.assertEqual([a.type,b.type], [WSMsgType.CLOSE, WSMsgType.CLOSE])
        await self.resume(first, False)
        await self.resume(second)
        await self.native.close()

    async def test_refresh_rebuilds_grant_across_gateway_and_booth_reconnects(self):
        epoch = 2**64 - 1
        await self.register_booth(epoch)
        token = await self.connect(True)
        (key,) = self.gateway.db.execute("SELECT key FROM browser_sessions").fetchone()
        self.assertNotEqual(key, token)
        await self.resume(token)
        first, _ = await self.open_tunnel(token, epoch)
        await first.close()
        await self.native.close()
        await self.gateway.revoke_booth(self.booth, forget=False)
        await self.resume(token)  # a disconnected booth does not sign out the browser
        self.gateway.grants.clear()
        await self.register_booth(epoch)
        await self.resume(token)
        second, _ = await self.open_tunnel(token, epoch)
        await second.close()
        await self.native.close()
        await self.gateway.revoke_booth(self.booth, forget=False)
        await self.register_booth(28)
        await self.resume(token)
        observer, _ = await self.open_tunnel(token)
        await observer.close()
        await self.native.close()

    async def test_reconnect_waits_for_closed_tunnel_but_rejects_two_live_connections(self):
        await self.register_booth(27)
        token = await self.connect(True)
        closed, reconnecting = asyncio.Event(), asyncio.Event()
        relay, lookup = self.gateway.relay, self.gateway.browser_grant

        async def delay_cleanup(browser, target):
            try:
                await relay(browser, target)
            finally:
                closed.set()
                await reconnecting.wait()

        def reconnect(request):
            reconnecting.set()
            return lookup(request)

        self.gateway.relay = delay_cleanup
        browser, _ = await self.open_tunnel(token, 27)
        async with self.client.get("/access/core", headers=self.browser(token)) as duplicate:
            self.assertEqual(duplicate.status, 401)
        async with asyncio.timeout(3):
            await browser.close()
            await closed.wait()
            self.gateway.relay = relay
            self.gateway.browser_grant = reconnect
            replacement, target = await self.open_tunnel(token, 27)
            await replacement.send_bytes(b"command")
            self.assertEqual(await target.receive_bytes(), b"command")
            await replacement.close()
        await self.native.close()

    async def test_late_booth_upgrade_cannot_attach_to_a_reconnected_browser(self):
        await self.register_booth(27)
        token = await self.connect(True)
        browser = await self.client.ws_connect("/access/core", headers=self.browser(token))
        opened = await self.native.receive_json(timeout=2)
        request = make_mocked_request("GET", "/agent/core", headers={
            "Authorization": f"Bearer {self.agent}", "X-Booth-Session": opened["session"],
        })
        grant, = self.gateway.grants.values()
        target = AsyncMock()
        started, release = asyncio.Event(), asyncio.Event()

        async def slow_upgrade(request):
            started.set()
            await release.wait()

        target.prepare.side_effect = slow_upgrade
        async with asyncio.timeout(3):
            with patch.object(self.gateway, "websocket", return_value=target):
                late = asyncio.create_task(self.gateway.agent_core(request))
                await started.wait()
            grant.agent.set_exception(TimeoutError())
            self.assertEqual((await browser.receive()).type, WSMsgType.CLOSE)
            replacement = await self.client.ws_connect("/access/core", headers=self.browser(token))
            reopened = await self.native.receive_json(timeout=2)
            self.assertNotEqual(opened["session"], reopened["session"])
            pending = grant.agent
            release.set()
            await late
            self.assertFalse(pending.done())
            current = await self.client.ws_connect("/agent/core", headers={
                "Authorization": f"Bearer {self.agent}", "X-Booth-Session": reopened["session"],
            })
            await replacement.send_bytes(b"command")
            self.assertEqual(await current.receive_bytes(), b"command")
            await replacement.close()
        await self.native.close()

    async def test_logout_expiry_passcode_rotation_and_disabling_access_revoke_saved_sessions(self):
        await self.register_booth(11)
        await self.resume("invalid", False)
        for method, path in (("POST", "/access/resume"), ("DELETE", "/access/session")):
            async with self.client.request(method, path, headers={"Origin": "https://plan.gkbj.org"}) as response:
                self.assertEqual(response.status, 403)
        token = await self.connect(True)
        async with self.client.delete("/access/session", headers=self.browser(token)) as response:
            self.assertEqual(response.status, 204)
            self.assertEqual(response.cookies[COOKIE]["max-age"], "0")
        await self.resume(token, False)
        token = await self.connect(True)
        self.gateway.grants.clear()
        self.gateway.db.execute("UPDATE browser_sessions SET expires=0")
        await self.resume(token, False)
        token = await self.connect(True)
        self.gateway.grants.clear()
        self.profile["passcode"] = "53536363"
        await self.set_profile(11)
        await self.resume(token, False)
        token = await self.connect(True)
        self.profile["enabled"] = False
        await self.set_profile()
        await self.resume(token, False)
        self.profile["enabled"] = True
        await self.set_profile(11)
        await self.resume(token, False)
        await self.native.close()

    async def test_saved_sessions_are_bounded_without_evicting_the_active_operator(self):
        await self.register_booth(23)
        first = await self.connect(True)
        browser, _ = await self.open_tunnel(first, 23)
        tokens = [await self.connect(False) for _ in range(9)]
        self.assertEqual(self.gateway.db.execute("SELECT COUNT(*) FROM browser_sessions").fetchone()[0], 8)
        await self.resume(first)
        await self.resume(tokens[0], False)
        await self.resume(tokens[-1])
        await browser.close()
        await self.native.close()

    async def open_tunnel(self, token, epoch=None):
        browser = await self.client.ws_connect("/access/core", headers={"Origin": self.gateway.origin, "Cookie": f"{COOKIE}={token}"})
        opened = await self.native.receive_json(timeout=2)
        self.assertEqual((opened["event"], opened["operate"], opened["control_epoch"]), ("open", epoch is not None, epoch))
        target = await self.client.ws_connect("/agent/core", headers={
            "Authorization": f"Bearer {self.agent}", "X-Booth-Session": opened["session"],
        })
        audit = await self.native.receive_json(timeout=2)
        self.assertEqual(audit["entries"][0]["source"], "mypresenter_web_control" if epoch is not None else "mypresenter_web")
        return browser, target

    async def assert_upload_status(self, token, status):
        async with self.client.post(self.upload_path, headers={"Origin": self.gateway.origin, "Cookie": f"{COOKIE}={token}"}) as reply:
            self.assertEqual(reply.status, status)

    async def handover(self, token, take):
        async with self.client.post("/access/control", headers={"Origin": self.gateway.origin, "Cookie": f"{COOKIE}={token}"},
                                    json={"take": take}) as reply:
            self.assertEqual(reply.status, 200)
            self.assertEqual(await reply.json(), {"controlling": take})

    async def test_valid_browsers_can_monitor_and_the_latest_takeover_wins(self):
        self.native = await self.client.ws_connect(f"/agent/control/{self.booth}", headers={
            "Authorization": f"Bearer {self.agent}", "X-Booth-Enrollment": self.gateway.enrollment,
        })
        await self.set_profile(17)
        first = await self.connect(False)
        controller, _ = await self.open_tunnel(first, 17)
        await self.assert_upload_status(first, 503)
        second = await self.connect(True)
        observer, _ = await self.open_tunnel(second)
        await self.assert_upload_status(second, 403)
        await self.handover(second, True)
        closed = await controller.receive(timeout=2)
        self.assertEqual((closed.type, closed.data), (WSMsgType.CLOSE, 4003))
        self.assertEqual((await observer.receive(timeout=2)).type, WSMsgType.CLOSE)
        await self.resume(first, transferred=True)
        await self.resume(second)
        await self.assert_upload_status(first, 403)
        second_control, _ = await self.open_tunnel(second, 17)
        first_monitor, _ = await self.open_tunnel(first)
        await self.handover(first, True)
        self.assertEqual((await second_control.receive(timeout=2)).data, 4003)
        self.assertEqual((await first_monitor.receive(timeout=2)).type, WSMsgType.CLOSE)
        first_control, _ = await self.open_tunnel(first, 17)
        await self.handover(first, False)
        self.assertEqual((await first_control.receive(timeout=2)).type, WSMsgType.CLOSE)
        third = await self.connect(False)
        third_control, _ = await self.open_tunnel(third, 17)
        await self.set_profile()
        self.assertEqual((await third_control.receive(timeout=2)).type, WSMsgType.CLOSE)
        async with self.client.post("/access/session", headers={"Origin": "https://plan.gkbj.org"}, json={}) as reply:
            self.assertEqual(reply.status, 403)
        await self.native.close()

    async def test_root_bundle_uses_the_presenter_host(self):
        for host, body in (("presenter.gkbj.org", "fixture for myPresenter Web"),
                           ("plan.gkbj.org", "other site"), ("mypresenter.gkbj.org", "other site")):
            async with self.client.get("/", headers={"Host": host}) as response:
                self.assertEqual(await response.text(), body)
                self.assertEqual(response.headers.get("Cross-Origin-Embedder-Policy"),
                                 "require-corp" if host == "presenter.gkbj.org" else None)
        headers = {"Host": "presenter.gkbj.org"}
        async with self.client.get("/flutter_bootstrap.js", headers=headers) as response:
            self.assertEqual(await response.text(), "// fixture")
        async with self.client.get("/access", headers=headers, allow_redirects=False) as response:
            self.assertEqual((response.status, response.headers["Location"]), (308, "/"))
