"""Exercise the public API with real HTTP, cookie and SQLite boundaries."""

import asyncio
import json
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from aiohttp import DummyCookieJar, WSServerHandshakeError, web
from aiohttp.test_utils import TestClient, TestServer

from access import Gateway
from myplan import COOKIE, MyPlan
from plan_conflicts import merge_plan

NATIVE = {"X-MyPlan-Client": "native"}
BOOTH = "TESTBOOTH123"
API = "/plan/api"
BASE = f"{API}/booths/{BOOTH}"
BODY = {"phone": "08123456789", "otp": "1234"}
FRESH = "ABCD2345EFGH6789JKLM"
AGENT = {"Authorization": "Bearer " + "A" * 60}
PROFILE = {"name": "Booth Mac", "passcode": "00128342", "enabled": True, "frameRate": "59.94",
           "planFiles": True, "planFeatures": ["canva", "planMaterials"], "browserControl": True, "controlEpoch": 3}
PAIR = {"accessId": "abcd-2345-efgh-6789-jklm", "passcode": PROFILE["passcode"]}


class PlanDeviceCase(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.member = "one"
        self.doc = {"id": "service", "name": "Morning", "revision": "1", "segments": [
            {"id": "main", "name": "Sermon", "items": [
                {"id": "talk", "placeholder": "Grace", "libraryCategory": "PPT"}]}]}
        self.writes = 0
        await self.start()
        with self.db:
            self.db.execute("INSERT INTO booths VALUES (?, 'test', '', 'Booth', 1, 123)", (BOOTH,))
            for who in ("one", "two"):
                self.db.execute("INSERT INTO plan_access VALUES ('church',?)", (who,))
                self.db.execute("INSERT INTO plan_guidelines VALUES ('church',?,1,1)", (who,))
                self.db.execute("INSERT INTO pairings(account,booth) VALUES (?,?)", ("church:"+who, BOOTH))
        self.headers = await self.login()

    async def start(self):
        self.gateway = Gateway(self.root/"test.db", "g"*32, "e"*32, "http://127.0.0.1")
        self.plan = MyPlan(self.gateway, "http://127.0.0.1", "http://127.0.0.1/api", "church")
        self.plan.faith = self.faith
        self.db = self.gateway.db
        self.client = TestClient(TestServer(self.gateway.app(plan=self.plan)), cookie_jar=DummyCookieJar())
        await self.client.start_server()
        self.plan.origin = str(self.client.make_url("/")).rstrip("/")
        self.web = {"Origin": self.plan.origin}
        self.gateway.controls[BOOTH] = self
        self.gateway.plan_call = self.exchange
        self.gateway.plan_features[BOOTH] = {"planMaterials", "pptx"}

    closed = False

    async def exchange(self, booth, client, action, **kwargs):
        snapshot = {"planProtocol": 60, "planCategories": True, "rundowns": [self.doc]}
        if not action:
            return snapshot, "e"
        body = action(snapshot)
        self.writes += 1
        self.doc = body["editRundown"]["replace"] | {"revision": str(self.writes+1)}
        return {"done": {"id": "service", "revision": self.doc["revision"]}}, "e"

    async def faith(self, method, path, **kwargs):
        member = {"id": self.member, "church_id": "church", "is_active": True, "phone": BODY["phone"],
                  "full_name": "PIC " + self.member}
        if path == "/member-auth/verify-otp":
            return {"access_token": "faithflow", "member": member}
        if path == "/auth/login":
            return {"access_token": "a"*36}
        if path == "/auth/me" and kwargs.get("token") == "Bearer "+"a"*36:
            return {"id": "admin", "role": "super_admin", "is_active": True}
        if path == "/members/" + self.member:
            return member
        raise web.HTTPUnauthorized()

    async def login(self, headers=NATIVE):
        async with self.client.post(API+"/otp/verify", headers=headers, json=BODY) as reply:
            self.assertEqual(reply.status, 200, await reply.text())
            data = await reply.json()
            self.assertNotIn("Set-Cookie", reply.headers)
            self.assertGreater(data["expires"], time.time())
            return NATIVE | {"Authorization": "Bearer "+data["token"]}

    async def stop(self):
        self.gateway.controls.clear()
        await self.client.close()
        self.db.close()

    async def asyncTearDown(self):
        await self.stop()

    async def test_public_desktop_requires_both_a_live_profile_and_a_signed_in_pic(self):
        url = "/agent/control/" + FRESH
        async with self.client.ws_connect(url, headers=AGENT) as desktop:
            # Events may precede the first profile. None can open a remote or register the booth.
            await desktop.send_json({"event": "plans_changed"})
            await desktop.send_json({"event": "canva_code", "source": "a" * 64})
            await desktop.send_json(PROFILE)
            self.assertEqual(await desktop.receive_json(timeout=2), {"event": "state", "entries": []})
            self.assertNotIn(FRESH, self.gateway.controls)
            self.assertNotIn(FRESH, self.gateway.plan_features)
            self.assertNotIn(FRESH, self.gateway.control_booths)
            self.assertNotIn(PROFILE["passcode"], repr(self.gateway.waiting[FRESH]))
            self.assertEqual((await self.client.post("/access/session", json=PAIR,
                headers={"Origin": self.gateway.origin})).status, 401)
            self.assertEqual((await self.client.post(API+"/booths", headers=self.web, json=PAIR)).status, 401)
            self.gateway.plan_key = "x"*40
            internal = {"Authorization": "Bearer "+self.gateway.plan_key, "X-Plan-Account": "church:one"}
            self.assertEqual((await self.client.post("/internal/plan/booths", headers=internal, json=PAIR)).status, 401)
            self.assertEqual((await self.client.post(API+"/booths", headers=self.headers,
                json=PAIR | {"passcode": "12345678"})).status, 401)
            self.assertIsNone(self.gateway.booth(FRESH))
            self.assertFalse(self.gateway.remote.lookup(FRESH, "a" * 64))
            reply = await self.client.post(API+"/otp/verify", headers=self.web, json=BODY)
            pic = self.web | {"Cookie": COOKIE+"="+reply.cookies[COOKIE].value}
            reply = await self.client.post(API+"/booths", headers=pic, json=PAIR)
            self.assertEqual(reply.status, 200)
            row, = [row for row in await reply.json() if row["id"] == FRESH]
            self.assertTrue(row["online"])
            self.assertEqual(row["name"], "Booth Mac")
            self.assertNotIn(FRESH, self.gateway.waiting)
            self.assertEqual(self.gateway.control_booths[FRESH], 3)
            self.assertEqual(self.gateway.plan_features[FRESH], {"canva", "planMaterials"})
            self.assertIn(FRESH, self.gateway.plan_file_booths)
            self.assertEqual(self.db.execute("SELECT rate FROM booth_frame_rates WHERE booth=?", (FRESH,)).fetchone()[0], "59.94")
            self.assertEqual(self.gateway.booth(FRESH)["token"], self.gateway.digest("agent", FRESH, "A"*60))
            self.assertEqual((await desktop.receive_json(timeout=2))["entries"][0]["source"], "myplan")
            self.assertEqual((await self.client.post("/access/session", json=PAIR,
                headers={"Origin": self.gateway.origin})).status, 204)
        await self.stop()
        await self.start()
        with self.assertRaises(WSServerHandshakeError) as failure:
            await self.client.ws_connect(url, headers={"Authorization": "Bearer "+"B"*60})
        self.assertEqual(failure.exception.status, 403)
        async with self.client.ws_connect(url, headers=AGENT) as desktop:
            await desktop.send_json(PROFILE)
            self.assertIn("phoneCode", await desktop.receive_json(timeout=2))
            self.assertEqual((await self.client.post(API+"/booths", headers=self.headers, json=PAIR)).status, 200)
            self.assertEqual(self.db.execute("SELECT COUNT(*) FROM pairings WHERE booth=?", (FRESH,)).fetchone()[0], 1)

    async def test_public_desktop_discard_disabled_disconnected_and_stale_profiles(self):
        url = "/agent/control/" + FRESH
        for h in ({}, AGENT | self.web, AGENT | {"X-Booth-Enrollment":"wrong"}):
            with self.assertRaises(WSServerHandshakeError) as failure:
                await self.client.ws_connect(url, headers=h)
            self.assertEqual(failure.exception.status, 403)
        async with self.client.ws_connect(url, headers=AGENT) as desktop:
            with self.assertRaises(WSServerHandshakeError) as failure:
                await self.client.ws_connect(url, headers=AGENT)
            self.assertEqual(failure.exception.status, 409)
            for change in ({"enabled":False}, {"passcode":"00998877"}, {}):
                await desktop.send_json(PROFILE | change)
                await desktop.receive_json(timeout=2)
                if not change:
                    self.gateway.waiting[FRESH].seen -= 31
                self.assertEqual((await self.client.post(API+"/booths", headers=self.headers, json=PAIR)).status, 401)
        self.assertNotIn(FRESH, self.gateway.waiting)
        self.assertIsNone(self.gateway.booth(FRESH))
        self.assertEqual((await self.client.post(API+"/booths", headers=self.headers, json=PAIR)).status, 401)

    async def test_public_desktop_inherits_per_booth_limits_across_connections(self):
        for attempt in range(2):
            async with self.client.ws_connect("/agent/control/"+FRESH, headers=AGENT) as desktop:
                await desktop.send_json(PROFILE)
                await desktop.receive_json(timeout=2)
                if attempt == 0:
                    for _ in range(6):
                        bad = await self.client.post(API+"/booths", headers=self.headers, json=PAIR | {"passcode":"000000"})
                        self.assertEqual(bad.status, 401)
                else:
                    self.assertEqual((await self.client.post(API+"/booths", headers=self.headers, json=PAIR)).status, 429)
        self.assertIsNone(self.gateway.booth(FRESH))

    async def test_short_pairing_stays_unique_and_accepts_legacy_without_invalidating_browsers(self):
        url = "/agent/control/" + FRESH
        profile = PROFILE | {"pairingCode": "0012"}
        async with self.client.ws_connect(url, headers=AGENT) as desktop:
            await desktop.send_json(profile)
            state = await desktop.receive_json(timeout=2)
            alias = state["accessId"]
            self.assertRegex(alias, "^[A-Z0-9]{6}$")
            self.assertNotIn("0012", str(state))
            short = {"accessId": alias.lower(), "passcode": "0012"}
            for bad in (12, "12", "00012", PROFILE["passcode"]):
                self.assertEqual((await self.client.post(API+"/booths", headers=self.headers,
                    json=short | {"passcode": bad})).status, 401)
            self.assertEqual((await self.client.post("/access/session", json=short,
                headers={"Origin": self.gateway.origin})).status, 401)
            reply = await self.client.post(API+"/booths", headers=self.headers, json=short)
            self.assertEqual(reply.status, 200)
            self.assertEqual([r["id"] for r in await reply.json() if r.get("paired")], [FRESH])
            await desktop.receive_json(timeout=2)
            self.assertNotIn("0012", self.db.execute("SELECT pin FROM booth_codes WHERE booth=?", (FRESH,)).fetchone()[0])
            other = "A2C4Z6" if alias != "A2C4Z6" else "A2C4Z7"
            with patch.object(self.gateway, "candidate_id", side_effect=[alias, other]):
                self.assertEqual(self.gateway.short_id("other"), other)
            for body in (PAIR, short):
                reply = await self.client.post("/access/session", json=body, headers={"Origin": self.gateway.origin})
                self.assertEqual(reply.status, 204)
            await desktop.send_json(profile)
            self.assertEqual(len((await desktop.receive_json(timeout=2))["devices"]), 3)
        await self.stop()
        await self.start()
        async with self.client.ws_connect(url, headers=AGENT) as desktop:
            await desktop.send_json(profile)
            state = await desktop.receive_json(timeout=2)
            self.assertEqual((state["accessId"], len(state["devices"])), (alias, 3))

    async def test_pin_attempts_are_shared_between_pic_and_browser(self):
        async with self.client.ws_connect("/agent/control/"+FRESH, headers=AGENT) as desktop:
            await desktop.send_json(PROFILE | {"passcode":"0056", "pairingCode":"0056"})
            before = (await desktop.receive_json(timeout=2))["accessId"]
        async with self.client.ws_connect("/agent/control/"+FRESH, headers=AGENT) as desktop:
            await desktop.send_json(PROFILE | {"passcode":"0056", "pairingCode":"0056"})
            alias = (await desktop.receive_json(timeout=2))["accessId"]
            self.assertEqual(before, alias)
            short = {"accessId": alias, "passcode": "0056"}
            self.assertEqual((await self.client.post(API+"/booths", headers=self.headers, json=short)).status, 200)
            for _ in range(5):
                result = await self.client.post(API+"/booths", headers=self.headers, json=short | {"passcode": "7777"})
                self.assertEqual(result.status, 401)
            response = await self.client.post("/access/session", headers={"Origin": self.gateway.origin}, json=short)
            self.assertEqual(response.status, 429)
            self.assertGreater(int(response.headers["Retry-After"]), 800)

    async def test_pic_device_survives_time_and_disconnect_is_scoped_to_one_booth_and_one_device(self):
        async with self.client.ws_connect("/agent/control/"+FRESH, headers=AGENT) as desktop:
            await desktop.send_json(PROFILE | {"pairingCode":"0042"})
            code = (await desktop.receive_json(timeout=2))["accessId"]
            pic = self.headers | {"X-MyPlan-Platform": "ios"}
            short = {"accessId":code, "passcode":"0042"}
            self.assertEqual((await self.client.post(API+"/booths", headers=pic, json=short)).status, 200)
            await desktop.receive_json(timeout=2)
            login = await self.client.post(API+"/otp/verify", headers=self.web, json=BODY)
            browser = self.web | {"Cookie":COOKIE+"="+login.cookies[COOKIE].value, "User-Agent":"Chrome/127 Windows"}
            future = time.time()+10*365*86400
            with patch("myplan.time.time", return_value=future):
                for who in (browser, pic):
                    me = await self.client.get(API+"/me", headers=who)
                    self.assertEqual(me.status, 200)
                    self.assertGreater((await me.json())["expires"], future)
                    self.assertEqual(len(await (await self.client.get(API+"/booths", headers=who)).json()), 2)
            stream = await self.client.get(f"{API}/booths/{FRESH}/events", headers=pic)
            self.assertEqual(await stream.content.readuntil(b"\n\n"), b": Ready\n\n")
            rows = self.plan.devices(FRESH)
            self.assertEqual(len(rows), 2)
            handle, = [d["id"] for d in rows if d["device"] == "iOS"]
            url = f"/agent/devices/{FRESH}/{handle}"
            for h in ({}, pic, AGENT | self.web):
                self.assertEqual((await self.client.delete(url, headers=h)).status, 403)
            self.assertEqual((await self.client.delete(url, headers=AGENT)).status, 204)
            self.assertIn(b"event: disconnected", await asyncio.wait_for(stream.read(), 2))
            self.assertEqual((await self.client.delete(url, headers=AGENT)).status, 404)
            self.assertEqual(len(await (await self.client.get(API+"/booths", headers=browser)).json()), 2)
            self.assertEqual([r["id"] for r in await (await self.client.get(API+"/booths", headers=pic)).json()], [BOOTH])
            for path in ("/plans", "/events"):
                self.assertEqual((await self.client.get(f"{API}/booths/{FRESH}"+path, headers=pic)).status, 403)
            self.assertEqual((await self.client.patch(f"{API}/booths/{FRESH}", headers=pic, json={"alias":"new"})).status, 403)
            self.assertEqual((await self.client.post(API+"/booths", headers=pic, json=short)).status, 200)
            self.assertNotIn(handle, [r["id"] for r in self.plan.devices(FRESH)])
            self.assertEqual((await self.client.delete(API+"/me", headers=pic)).status, 200)
            self.assertEqual(len(self.plan.devices(FRESH)), 1)

    def edit(self, name="Evening"):
        return {"kind": "editRundown", "epoch": "e", "edit": {
            "id": "service", "baseRevision": "1", "replace": self.doc | {"name": name}}}


def song(ident, title, revision, lyric):
    return {"revision": revision, "presentation": {
        "id": ident, "name": title, "library": "Song", "selectedArrangement": "a",
        "arrangements": [{"id": "a", "groups": ["v", "v"]}],
        "groups": [{"id": "v", "name": "Verse", "slides": [{
            "id": "s", "enabled": True, "notes": "Private booth note",
            "elements": [{"text": {"text": lyric}}, {"file": "private-path"}]}]}]}}


def catalogue(*songs):
    return {"presentations": [{k: p["presentation"][k] for k in ("id", "name", "library")}
                              | {"revision": p["revision"]} for p in songs]
            + [{"id": "ppt", "library": "PPT", "name": "Deck", "revision": "3"}]}


class Devices(PlanDeviceCase):
    async def test_otp_channel_is_chosen_by_pic_and_fallback_is_confirmed_by_faithflow(self):
        sent = []

        async def directory(method, path, *, data):
            self.assertEqual((method, path), ("POST", "/member-auth/send-otp"))
            self.assertEqual(set(data), {"phone", "channel", "church_id"})
            self.assertEqual(data["church_id"], "church")
            sent.append(data["channel"])
            if len(sent) == 3:
                raise web.HTTPForbidden()
            return {"channel_used": "sms", "member_preview": {"private": True}}

        self.plan.faith = directory
        url = API + "/otp/send"
        for bad in ("email", None, {}, "SMS"):
            response = await self.client.post(url, headers=NATIVE, json={"phone": BODY["phone"], "channel": bad})
            self.assertEqual(response.status, 400)
        for index, (headers, payload, expected) in enumerate([
            (NATIVE, {"channel": "sms"}, "sms"),
            (self.web, {"channel": "whatsapp"}, "sms"),
            (NATIVE, {}, "whatsapp"),
            (self.web, {}, "sms"),
        ]):
            phone = BODY["phone"] if index % 2 else "+62" + BODY["phone"][1:]
            async with self.client.post(url, headers=headers, json={"phone": phone, **payload}) as result:
                self.assertEqual(result.status, 200)
                self.assertEqual(await result.json(), {"sent": True, "channel": expected})
                self.assertNotIn("Set-Cookie", result.headers)
        limited = await self.client.post(url, headers=NATIVE, json={"phone": BODY["phone"], "channel": "sms"})
        self.assertEqual(limited.status, 429)
        self.assertEqual(sent, ["sms", "whatsapp", "whatsapp", "whatsapp"])

    async def test_cookie_and_native_credentials_never_interchange(self):
        url = API+"/otp/verify"
        for bad in ({}, NATIVE | self.web, NATIVE | {"Cookie": "x=y"}, NATIVE | {"Sec-Fetch-Site": "cross-site"}):
            self.assertEqual((await self.client.post(url, headers=bad, json=BODY)).status, 403)
        reply = await self.client.post(url, headers=self.web, json=BODY)
        self.assertEqual(await reply.json(), {"name": "PIC one"})
        cookie = reply.cookies[COOKIE]
        self.assertTrue(cookie["httponly"])
        self.assertEqual(cookie["samesite"], "Strict")
        token = self.headers["Authorization"].split()[1]
        self.assertNotIn(token, [r["token"] for r in self.db.execute("SELECT token FROM plan_sessions")])
        for h in ({"Cookie": COOKIE+"="+token}, NATIVE | {"Authorization": "Bearer "+cookie.value},
                  {"Authorization": "Bearer "+token}, {}):
            self.assertEqual((await self.client.get(API+"/me", headers=h)).status, 401)
        self.assertEqual((await self.client.get(BASE+"/events?token="+token, headers=NATIVE)).status, 401)
        with self.db:
            self.db.execute("UPDATE plan_sessions SET expires=0")
        self.assertEqual((await self.client.get(API+"/me", headers=self.headers)).status, 401)

    async def test_only_still_valid_legacy_pic_sessions_become_persistent(self):
        browser = await self.client.post(API+"/otp/verify", headers=self.web, json=BODY)
        headers = self.web | {"Cookie": COOKIE+"="+browser.cookies[COOKIE].value}
        with self.db:
            self.db.execute("UPDATE plan_sessions SET expires=?", (int(time.time())+900,))
        renewed = await self.client.get(API+"/me", headers=headers)
        self.assertEqual(renewed.status, 200)
        self.assertTrue(renewed.cookies[COOKIE]["httponly"])
        with patch("myplan.time.time", return_value=time.time()+86400):
            self.assertEqual((await self.client.get(API+"/me", headers=headers)).status, 200)
            self.assertEqual((await self.client.get(API+"/me", headers=self.headers)).status, 401)

    async def test_account_switch_logout_and_sse_revocation(self):
        me = await (await self.client.get(API+"/me", headers=self.headers)).json()
        self.member = "two"
        headers = await self.login(self.headers)
        self.assertEqual((await self.client.get(API+"/me", headers=self.headers)).status, 401)
        wrong = headers | {"X-MyPlan-Account": me["account"]}
        self.assertEqual((await self.client.post(BASE+"/plans", headers=wrong, json=self.edit())).status, 401)
        self.assertEqual(self.writes, 0)
        stream = await self.client.get(BASE+"/events", headers=headers)
        self.assertEqual(await stream.content.readuntil(b"\n\n"), b": Ready\n\n")
        self.gateway.plans_changed(BOOTH)
        self.assertIn(b"event: booth", await asyncio.wait_for(stream.content.readuntil(b"\n\n"), 2))
        admin = await self.client.post(API+"/admin/session", headers=NATIVE,
                                       json={"email": "a@example.test", "password": "local"})
        auth = NATIVE | {"Authorization": "Bearer "+(await admin.json())["token"]}
        self.assertNotIn("Set-Cookie", admin.headers)
        self.assertEqual((await self.client.get(API+"/me", headers=auth)).status, 401)
        self.assertEqual((await self.client.delete(API+"/admin/members/two", headers=auth)).status, 200)
        self.assertIn(b"event: expired", await asyncio.wait_for(stream.read(), 2))
        self.assertEqual((await self.client.get(API+"/me", headers=headers)).status, 401)
        self.assertEqual((await self.client.delete(API+"/admin/session", headers=auth)).status, 200)
        self.assertEqual((await self.client.get(API+"/admin/session", headers=auth)).status, 401)
        self.member = "one"
        login = await self.login()
        self.assertEqual((await self.client.delete(API+"/me", headers=login)).status, 200)
        self.assertEqual((await self.client.get(API+"/booths", headers=login)).status, 401)

    async def test_lost_response_restart_and_changed_payload(self):
        headers = self.headers | {"Idempotency-Key": "a"*32}
        url = BASE+"/plans"
        body = self.edit()
        for _ in range(2):
            reply = await self.client.post(url, headers=headers, json=body)
            self.assertEqual(reply.status, 200, await reply.text())
            self.assertEqual((await reply.json())["revision"], "2")
            await self.stop()
            await self.start()
        self.assertEqual(self.writes, 1)
        self.assertEqual((await self.client.post(url, headers=headers, json=self.edit("Other"))).status, 409)
        self.db.execute("DELETE FROM pairings")
        self.assertEqual((await self.client.post(url, headers=headers, json=body)).status, 404)

    async def test_queued_copy_cannot_run_while_live_or_after_revocation(self):
        url = BASE+"/plans"
        await self.client.get(url, headers=self.headers)
        self.gateway.controls.clear()
        headers = self.headers | {"Idempotency-Key": "b"*32}
        first = await self.client.post(url, headers=headers, json=self.edit())
        self.assertEqual(first.status, 202, await first.text())
        self.assertEqual(await first.json(), await (await self.client.post(url, headers=headers, json=self.edit())).json())
        self.gateway.controls[BOOTH] = self
        pending, = self.plan.ready_transfers({BOOTH})
        self.plan.speakers.set_live(BOOTH, "service")
        self.assertFalse(self.plan.ready_transfers({BOOTH}))
        self.assertEqual((await self.client.post(url, headers=self.headers, json=self.edit())).status, 423)
        self.plan.speakers.set_live(BOOTH, "")
        with self.db:
            self.db.execute("DELETE FROM plan_access WHERE member='one'")
        with self.assertRaises(web.HTTPConflict):
            self.plan.authorized_replay(pending, {"rundowns": [self.doc]})
        self.assertEqual(self.writes, 0)

    async def respond_to_catalogue(self, desktop, snapshot, responses):
        invitation = await desktop.receive_json(timeout=3)
        self.assertTrue(invitation["plan"])
        headers = AGENT | {"X-Booth-Session": invitation["session"]}
        async with self.client.ws_connect("/agent/core", headers=headers) as conn:
            self.assertIn("hello", await conn.receive_json(timeout=2))
            await conn.send_json({"welcome": {"protocolMinor": 66, "session": "a"}})
            await conn.send_json({"snapshot": snapshot})
            shelf = (await conn.receive_json(timeout=2))["request"]
            self.assertEqual(shelf["listMedia"], {})
            await conn.send_json({"response": {"id": shelf["id"], "mediaShelf": {"assets": [
                {"name": "Sunday", "path": "booth-only/sunday.jpg", "foreground": True}]}}})
            for value in responses:
                req = (await conn.receive_json(timeout=2))["request"]
                self.assertEqual(req["getPresentation"], {"id": value["presentation"]["id"]})
                await conn.send_json({"response": {"id": req["id"], "presentation": value}})
            await asyncio.wait_for(self.plan.library.jobs[BOOTH], 3)

    async def test_no_pic_open_then_changed_song_then_pc_and_gateway_stop(self):
        del self.gateway.plan_call  # exercise the real read-only WebSocket channel
        self.gateway.controls.clear()
        with self.db:
            self.db.execute("UPDATE booths SET token=? WHERE id=?", (self.gateway.digest("agent", BOOTH, "A"*60), BOOTH))
        first = song("first", "Faith", "1", "First version")
        second = song("second", "Peace", "1", "Second song")
        updated = song("first", "Faith", "2", "Baru hari ini")
        async with self.client.ws_connect("/agent/control/"+BOOTH, headers=AGENT) as desktop:
            await desktop.send_json(PROFILE)
            self.assertEqual((await desktop.receive_json(timeout=2))["event"], "state")
            await self.respond_to_catalogue(desktop, catalogue(first, second), [first, second])
            await desktop.send_json({"event": "plans_changed"})
            await self.respond_to_catalogue(desktop, catalogue(updated, second), [updated])
            self.assertEqual(self.writes, 0)
        await self.stop()
        await self.start()
        self.gateway.controls.clear()
        self.headers = await self.login()
        data = await (await self.client.get(BASE+"/plans", headers=self.headers)).json()
        self.assertFalse(data["confirmed"])
        self.assertEqual([m["name"] for m in data["mediaCatalog"]], ["Sunday"])
        self.assertNotIn("booth-only", str(data))
        self.assertEqual([p["id"] for p in data["presentations"] if p.get("savedSlides")], ["first", "second"])
        self.assertNotIn("Baru hari ini", str(data))
        for query, keys in [("hari INI", ["first"]), ("First version", []), ("booth note", [])]:
            found = await self.client.post(BASE+"/library/search", json={"query":query}, headers=self.headers)
            self.assertEqual([p["id"] for p in await found.json()], keys)
        url = BASE+"/library/first/preview"
        preview = await self.client.get(url, headers=self.headers)
        self.assertIn("no-store", preview.headers["Cache-Control"])
        saved = await preview.json()
        self.assertEqual(saved["slides"], [{"section":"Verse", "text":"Baru hari ini"}])
        self.assertEqual(saved["screens"], [])
        self.assertEqual(saved["arrangements"][0]["groups"], ["v","v"])
        self.assertNotIn("private", str(saved).lower())
        with self.db:
            self.db.execute("DELETE FROM pairings WHERE account='church:one'")
        self.assertEqual((await self.client.get(url, headers=self.headers)).status, 404)
        self.assertEqual((await self.client.post(BASE+"/library/search", json={"query":"hari"}, headers=self.headers)).status, 404)

    async def test_shutdown_after_commit_keeps_booth_result_without_waiting_for_another_read(self):
        del self.gateway.plan_call
        self.gateway.controls.clear()
        with self.db:
            self.db.execute("UPDATE booths SET token=? WHERE id=?", (self.gateway.digest("agent", BOOTH, "A"*60), BOOTH))
        snapshot = {"rundowns": [self.doc]}
        url = BASE + "/plans"
        async with self.client.ws_connect("/agent/control/" + BOOTH, headers=AGENT) as desktop:
            await desktop.send_json(PROFILE)
            await desktop.receive_json(timeout=2)
            await self.respond_to_catalogue(desktop, snapshot, [])
            save = asyncio.create_task(self.client.post(url, headers=self.headers,
                                                       json=self.edit() | {"epoch": "a"}))
            invitation = await desktop.receive_json(timeout=3)
            headers = AGENT | {"X-Booth-Session": invitation["session"]}
            async with self.client.ws_connect("/agent/core", headers=headers) as conn:
                await conn.receive_json(timeout=2)
                await conn.send_json({"welcome": {"protocolMinor": 67, "session": "a"}})
                await conn.send_json({"snapshot": snapshot})
                req = (await conn.receive_json(timeout=2))["request"]
                self.assertEqual(req["editRundown"]["replace"]["name"], "Evening")
                commit = self.doc | {"revision": "2", "name": "Evening", "startMinute": 1110}
                await conn.send_json({"event": {"rundownChanged": {
                    "id": "service", "revision": "2", "rundown": commit}}})
                await conn.send_json({"response": {"id": req["id"], "done": {"id": "service", "revision": "2"}}})
                self.assertEqual((await save).status, 200)
        data = await (await self.client.get(url, headers=self.headers)).json()
        self.assertFalse(data["confirmed"])
        self.assertEqual(data["rundowns"], [commit])

    async def test_shared_lyrics_do_not_wait_for_a_connected_booth_and_keep_the_card_order(self):
        saved = song("known", "Morning", "1", "We sing")
        doc = saved["presentation"]
        doc["arrangements"][0]["groups"] = ["v", "c"]
        doc["groups"].append({"id": "c", "name": "Chorus", "slides": [
            {"id": "s2", "elements": [{"text": {"text": "Together"}}]}]})

        async def read(ident, _):
            self.assertEqual(ident, "known")
            return saved

        await self.plan.library.read(BOOTH, self, catalogue(saved), "e", read)
        self.gateway.lyrics_core = "ws://127.0.0.1:1/api"
        draft = {"id": "draft", "name": "We sing", "library": "Song", "groups": [
            {"id": "a", "slides": [{"id": "1", "elements": [{"text": {"text": "We sing"}}]}]},
            {"id": "b", "slides": [{"id": "2", "elements": [{"text": {"text": "Together"}}]}]}]}
        async def worker(body):
            if "checkLyrics" in body:
                self.assertEqual(body["checkLyrics"]["draft"], draft)
                return {"lyricReview": {"status": 2}}
            self.assertIn("proposeSong", body)
            return {"songProposal": {"presentation": draft}}

        async def unavailable(*args, **kwargs):
            self.fail("Review must not contact an online booth")

        self.gateway.plan_call = unavailable
        self.gateway.preparation_call = worker
        async def review(**json):
            response = await self.client.post(BASE + "/lyrics", json=json, headers=self.headers)
            self.assertEqual(response.status, 200, await response.text())
            return await response.json()

        self.assertEqual(await review(draft=draft), {"status": 2, "sharedReview": True})
        self.assertTrue((await review(text="We sing"))["fromLibrary"])
        draft.update(arrangements=[{"id": "x", "groups": ["b", "a", "b"]}], selectedArrangement="x")
        result = await review(text="Together")
        self.assertEqual(result["presentation"]["id"], "known")
        self.assertEqual(result["itemGroupOrder"], ["c", "v", "c"])
        self.assertNotIn("preparation", result)
        self.assertIn("preparation", await review(text="Together", title="New song"))
        self.assertEqual(self.writes, 0)

    async def test_offline_creation_is_shared_before_placement_and_retries_only_once(self):
        self.gateway.controls.clear()
        new = song("new", "Hope", "1", "From the PIC")["presentation"]
        slide = new["groups"][0]["slides"][0]
        slide["elements"].pop()
        slide.pop("notes")
        self.gateway.lyrics_core = "ws://127.0.0.1:1/api"

        async def propose(body):
            self.assertIn("proposeSong", body)
            return {"songProposal": {"presentation": new}}

        self.gateway.preparation_call = propose
        raw = {"title": "Hope", "text": "From the PIC"}
        result = await (await self.client.post(BASE+"/lyrics", json=raw, headers=self.headers)).json()
        data = {"presentation": new, "preparation": result["preparation"]}
        invalid = data | {"presentation": new | {"id": "other"}}
        self.assertEqual((await self.client.post(BASE+"/songs", json=invalid, headers=self.headers)).status, 403)
        for _ in range(2):
            saved = await (await self.client.post(BASE+"/songs", json=data, headers=self.headers)).json()
            self.assertTrue(saved["queued"])
        self.member = "two"
        other = await self.login()
        catalogue = await (await self.client.get(BASE+"/plans", headers=other)).json()
        self.assertEqual(catalogue["presentations"], [saved])
        self.assertEqual(catalogue["pending"], [])
        text = await (await self.client.get(BASE+"/library/new/preview", headers=other)).json()
        self.assertEqual(text["slides"][0]["text"], raw["text"])
        self.assertFalse(self.writes)

    async def test_booth_text_for_liturgy_and_bible_is_removed_with_the_source(self):
        sources = [song("a", "Bacaan", "1", "Bacaan baru"), song("b", "Mazmur", "1", "Mazmur baru")]
        for value, library in zip(sources, ["Liturgi", "Ayat"]):
            value["presentation"]["library"] = library
        async def read(ident, _):
            return sources[0 if ident == "a" else 1]
        await self.plan.library.read(BOOTH, self, catalogue(*sources), "e", read)
        self.assertEqual(len(self.plan.library.search(BOOTH, "baru")), 2)
        self.assertNotIn("private", str(self.plan.library.preview(BOOTH, "a")).lower())
        self.plan.library.remember(BOOTH, catalogue(sources[1]), "e")
        self.assertEqual([r["id"] for r in self.plan.library.search(BOOTH, "baru")], ["b"])
        with self.assertRaises(web.HTTPNotFound):
            self.plan.library.preview(BOOTH, "a")

    async def test_desktop_lyrics_round_trip_online_and_queued_without_changing_any_other_fields(self):
        doc = json.loads((Path(__file__).resolve().parents[1] / "contracts/myplan/lyrics.json").read_text())
        original = {"revision": "2", "presentation": doc}
        snapshot = catalogue(original) | {"planProtocol": 68}
        await self.plan.library.read(BOOTH, self, snapshot, "e", lambda *_: asyncio.sleep(0, original))
        updates = []

        async def exchange(booth, client, action, **kwargs):
            body = action(snapshot) if callable(action) else action
            if "getPresentation" in body:
                return {"presentation": original}, "e"
            update = body["editPresentation"]
            self.assertEqual(update["baseRevision"], "2")
            updates.append(update["ops"][0]["replace"])
            return {"done": {"id": "song", "revision": "3"}}, "e"

        self.gateway.plan_call = exchange
        url = BASE + "/songs/song"
        online = await (await self.client.get(url, headers=self.headers)).json()
        self.assertNotIn("Private", str(online))
        self.assertNotIn("Caption", str(online))
        self.assertEqual(online["presentation"]["arrangements"], doc["arrangements"])
        self.gateway.controls.clear()
        offline = await (await self.client.get(url, headers=self.headers)).json()
        self.assertEqual(offline["presentation"], online["presentation"])
        expected = json.loads(json.dumps(doc))
        # A blank protobuf slide omits elements on read. The booth relay requires an array on write.
        expected["groups"][1]["slides"][1]["elements"] = []
        for item in (expected, online["presentation"], offline["presentation"]):
            slides = item["groups"][0]["slides"]
            slides[0]["lyricLanguages"]["translations"][0]["text"] = "A new morning"
            slides[1]["elements"][0]["text"]["text"] = "Cahaya datang"
        self.gateway.controls[BOOTH] = self
        for entry in (online, offline):
            reply = await self.client.put(url, headers=self.headers, json=entry | {"baseRevision": "2"})
            self.assertEqual(reply.status, 200, await reply.text())
            self.gateway.controls.clear()
        queued = await (await self.client.get(url, headers=self.headers)).json()
        self.assertEqual(queued["presentation"], online["presentation"])
        self.gateway.controls[BOOTH] = self
        await self.plan.library.queue.dispatch(BOOTH)
        self.assertEqual(updates, [expected, expected])

    async def test_explicit_lyric_delete_survives_queue_restart_but_never_deletes_booth_notes(self):
        features = {"lyricEdits","lyricStructure","lyricMerge","lyricDelete"}
        self.gateway.plan_features[BOOTH].update(features)
        original = song("s","Morning","2","Original")
        pages = original["presentation"]["groups"][0]["slides"]
        pages[0]["elements"].pop()
        pages.insert(0, {"id":"a","enabled":True,"elements":[{"text":{"text":"Before"}}]})
        snap = catalogue(original)
        self.plan.library.remember(BOOTH, snap,"old")
        await self.plan.library.read(BOOTH, self, snap, "old", lambda *_: asyncio.sleep(0, original))
        self.gateway.controls.clear()
        url = BASE + "/songs/s"
        draft = await (await self.client.get(url, headers=self.headers)).json()
        self.assertEqual(draft["protectedSlideIds"], ["s"])
        self.assertNotIn("Private", str(draft))
        draft["presentation"]["groups"][0]["slides"].pop(0)
        result = await self.client.put(url, headers=self.headers, json=draft | {"baseRevision":"2","deletedSlideIds":["a"]})
        self.assertEqual(result.status,200,await result.text())
        draft = await (await self.client.get(url, headers=self.headers)).json()
        self.assertEqual(draft["protectedSlideIds"], ["s"])
        self.assertNotIn("_deletedSlideIds", str(draft))
        draft["presentation"]["name"]="Renamed"
        queued = await self.client.put(url, headers=self.headers, json=draft | {"baseRevision":draft["revision"]})
        self.assertEqual(queued.status,200,await queued.text())
        await self.stop()
        await self.start()
        self.gateway.plan_features[BOOTH].update(features)
        writes = []
        async def exchange(booth, client, action, **kwargs):
            request = action(snap) if callable(action) else action
            if "getPresentation" in request:
                return {"presentation": original},"new"
            writes.append(request["editPresentation"])
            return {"done":{"id":"s","revision":"3"}},"new"
        self.gateway.plan_call = exchange
        await self.plan.library.queue.dispatch(BOOTH)
        self.assertEqual(len(writes),1)
        self.assertEqual(writes[0]["deletedSlideIds"],["a"])
        self.assertEqual(writes[0]["ops"][0]["replace"],draft["presentation"])
        self.assertIsNone(self.plan.library.queue.get(BOOTH,"s"))

    async def test_queued_lyrics_survive_restart_and_preserve_booth_settings_and_receipts(self):
        queue = self.plan.library.queue
        original = song("s", "Morning", "2", "Original")
        slide = original["presentation"]["groups"][0]["slides"][0]
        slide["elements"].pop()
        slide["elements"][0]["text"]["font"] = "Booth font"
        await self.plan.library.read(BOOTH, self, catalogue(original), "old", lambda *_: asyncio.sleep(0, original))
        self.gateway.controls.clear()
        url = BASE + "/songs/s"
        first = await (await self.client.get(url, headers=self.headers)).json()
        self.assertNotIn("Private", str(first))
        self.assertNotIn("Booth font", str(first))
        first["presentation"]["groups"][0]["slides"][0]["elements"][0]["text"]["text"] = "After"
        edited = first | {"baseRevision": first["revision"]}
        saved = await self.client.put(url, headers=self.headers, json=edited)
        self.assertTrue((await saved.json())["queued"])
        self.assertEqual((await self.client.put(url, headers=self.headers, json=edited)).status, 409)
        self.assertEqual(self.plan.library.search(BOOTH, "Original"), [])
        self.assertEqual(self.plan.library.search(BOOTH, "after")[0]["id"], "s")
        self.assertEqual(queue.preview(queue.get(BOOTH, "s"))["arrangements"][0]["groups"], ["v", "v"])
        await self.stop()
        await self.start()
        queue = self.plan.library.queue
        writes = []

        async def exchange(booth, client, action, **kwargs):
            body = action(catalogue(original))
            if "getPresentation" in body:
                return {"presentation": original}, "new"
            update = body["editPresentation"]
            writes.append(update)
            original.update(presentation=update["ops"][0]["replace"], revision="3")
            raise web.HTTPServiceUnavailable()  # Disconnect after commit, before receipt.

        self.gateway.plan_call = exchange
        self.plan.speakers.set_live(BOOTH, "service")
        await queue.dispatch(BOOTH)
        self.assertFalse(writes)
        self.plan.speakers.set_live(BOOTH, "")
        await queue.dispatch(BOOTH)
        self.assertIsNotNone(queue.get(BOOTH, "s"))
        await queue.dispatch(BOOTH)
        self.assertIsNone(queue.get(BOOTH, "s"))
        self.assertEqual([w["baseRevision"] for w in writes], ["2"])
        final = original["presentation"]["groups"][0]["slides"][0]
        self.assertEqual(final["notes"], "Private booth note")
        self.assertEqual(final["elements"][0]["text"], {"text": "After", "font": "Booth font"})

    async def test_merged_lyrics_require_the_reviewed_queue_and_booth_versions(self):
        queue = self.plan.library.queue
        raw = song("s", "Grace", "1", "PIC")
        raw["presentation"]["groups"][0]["slides"][0]["elements"].pop()
        queue.save(BOOTH, "church:one", raw["presentation"], base="other")
        queue.finish(queue.get(BOOTH, "s"), issue="changed")
        current = json.loads(json.dumps(raw))
        current["presentation"]["name"] = "Booth edit"

        async def exchange(booth, client, action, **kwargs):
            self.assertEqual(action(catalogue(current)) if callable(action) else action, {"getPresentation": {"id": "s"}})
            return {"presentation": current}, "current"

        self.gateway.plan_call = exchange
        url = BASE + "/songs/s"
        pending = await (await self.client.get(url, headers=self.headers)).json()
        self.assertEqual(pending["comparison"]["presentation"]["name"], "Booth edit")
        data = pending | {"baseRevision": pending["revision"], "mergeSource": pending["comparison"]["proof"]}
        current["presentation"]["name"] = "Newer still"
        self.assertEqual((await self.client.put(url, headers=self.headers, json=data)).status, 409)
        self.assertEqual(queue.get(BOOTH, "s")["issue"], "changed")
        current["presentation"]["name"] = "Booth edit"
        self.assertEqual((await self.client.put(url, headers=self.headers, json=data)).status, 200)
        saved = queue.get(BOOTH, "s")
        self.assertEqual(saved["base"], self.plan.fingerprint(current["presentation"]))
        self.assertFalse(saved["issue"])
        self.assertEqual((await self.client.put(url, headers=self.headers, json=data)).status, 409)

    async def test_changed_song_and_revoked_pic_never_write_to_booth(self):
        queue = self.plan.library.queue
        raw = song("s", "Grace", "1", "PIC")
        raw["presentation"]["groups"][0]["slides"][0]["elements"].pop()
        queue.save(BOOTH, "church:one", raw["presentation"], base="other")
        queue.save(BOOTH, "church:two", raw["presentation"] | {"id": "t"})
        with self.db:
            self.db.execute("DELETE FROM plan_access WHERE member='two'")
        requests = []

        async def exchange(booth, client, action, **kwargs):
            requests.append(action(catalogue(raw)) if callable(action) else action)
            current = json.loads(json.dumps(raw))
            current["presentation"]["name"] = "Booth edit"
            return {"presentation": current}, "current"

        self.gateway.plan_call = exchange
        await queue.dispatch(BOOTH)
        self.assertEqual(requests, [{"getPresentation": {"id": "s"}}])
        self.assertEqual(queue.get(BOOTH, "t")["issue"], "access")
        self.assertEqual(queue.get(BOOTH, "s")["issue"], "changed")
        url = BASE + "/songs/s"
        pending = await (await self.client.get(url, headers=self.headers)).json()
        self.assertEqual(pending["presentation"]["name"], "Grace")
        data = pending | {"baseRevision": pending["revision"]}
        self.assertEqual((await self.client.put(url, headers=self.headers, json=data)).status, 409)
        self.assertEqual((await self.client.put(url, headers=self.headers, json=data | {"useBooth": True})).status, 200)
        self.assertIsNone(queue.get(BOOTH, "s"))

    async def test_offline_passage_uses_worker_then_booth_id_without_duplicate_or_premature_card(self):
        doc = {"id": "preview", "library": "Ayat", "name": "Yohanes 3:16 (TB)", "bibleReference": "Yohanes 3:16 TB",
               "groups": [{"id": "g", "slides": [{"id": "v", "elements": [{"text": {"text": "Dunia"}}]}]}]}
        self.plan.library.remember(BOOTH, {"rundowns": [self.doc], "planProtocol": 67, "planCategories": True}, "e")
        self.gateway.controls.clear()

        async def worker(body):
            if "listBibles" in body:
                return {"bibles": {"bibles": [{"abbreviation": "TB"}]}}
            if "lookupScripture" in body:
                return {"scripture": {"label": "Yohanes 3:16", "verses": [{}]}}
            if "searchScripture" in body:
                return {"scriptureHits": {"hits": [{"reference": "Yohanes 3:16"}]}}
            self.assertTrue(body["makeScripture"]["preview"])
            return {"presentation": {"presentation": doc.copy()}}

        self.gateway.preparation_call = worker
        self.assertEqual((await (await self.client.get(BASE+"/bibles", headers=self.headers)).json())[0]["abbreviation"], "TB")

        async def search(data):
            return await self.client.post(BASE+"/scripture", json=data, headers=self.headers)

        hits = await (await search({"bible": "TB", "query": "Dunia"})).json()
        args = {"bible": "TB", "query": hits["hits"][0]["reference"]}
        preview = await (await search(args)).json()
        save = args | {"save": True, "preparation": preview["preparation"]}
        self.assertEqual((await search(save | {"bible": "NIV"})).status, 409)
        item = await (await search(save)).json()
        self.assertTrue(item["queued"])
        self.assertEqual(item, await (await search(save)).json())
        self.assertEqual(item, (await (await search(args)).json())["existing"])
        added = {"id": "new", "presentation": {"presentationId": item["id"]}, "libraryCategory": "Ayat"}
        source = json.loads(json.dumps(self.doc))
        source["segments"][0]["items"].append(added)
        request = {"epoch": "e", "kind": "editRundown",
                   "edit": {"id": "service", "baseRevision": "1", "replace": source}}
        saved = await self.client.post(BASE+"/plans", headers=self.headers, json=request)
        self.assertEqual(saved.status, 202, await saved.text())
        self.gateway.controls[BOOTH] = self
        self.assertFalse(self.plan.ready_transfers({BOOTH}))
        snapshot = {"rundowns": [self.doc], "planProtocol": 67, "planCategories": True, "presentations": []}
        made = []
        loading = True
        not_ready = {"error": {"code": "ERROR_CODE_REJECTED", "message": "the Bibles are still loading"}}

        async def exchange(booth, client, action, **kwargs):
            body = action(snapshot) if callable(action) else action
            if loading:
                if "listBibles" in body:
                    return {"bibles": {}}, "e"
                return not_ready, "e"
            if "getPresentation" in body:
                return {"presentation": {"presentation": made[0]}}, "e"
            if body["makeScripture"]["preview"]:
                return {"presentation": {"presentation": doc}}, "e"
            made.append(doc | {"id": "booth-id"})
            snapshot["presentations"].append(made[0])
            raise web.HTTPServiceUnavailable()

        self.gateway.plan_call = exchange
        self.gateway.plan_features[BOOTH].add("scripture")
        self.gateway.lyrics_core = "test"
        # Opening the editor during startup must still return a usable server preview.
        self.assertEqual((await (await self.client.get(BASE+"/bibles", headers=self.headers)).json())[0]["abbreviation"], "TB")
        self.assertEqual((await (await search(args)).json())["existing"], item)
        self.assertEqual(await (await search(save)).json(), item)
        await self.plan.library.queue.dispatch(BOOTH)
        waiting = self.plan.library.queue.get(BOOTH, item["id"])
        self.assertEqual((waiting["token"], waiting["issue"]), (item["revision"], ""))
        self.assertFalse(self.plan.ready_transfers({BOOTH}))
        self.assertFalse(made)
        loading = False
        await self.plan.library.queue.dispatch(BOOTH)
        await self.plan.library.queue.dispatch(BOOTH)
        self.assertEqual(len(made), 1)
        row, = self.plan.ready_transfers({BOOTH})
        result = self.plan.authorized_replay(row, snapshot)["editRundown"]["replace"]
        self.assertEqual(result["segments"][0]["items"][-1]["presentation"]["presentationId"], "booth-id")

    async def test_never_mix_versions_or_read_during_live(self):
        library = self.plan.library
        old = song("song", "Grace", "1", "Old")
        new = song("song", "Grace", "2", "New")
        reads = []

        async def read(ident, _):
            reads.append(ident)
            return old

        self.plan.speakers.set_live(BOOTH, "service")
        await library.read(BOOTH, self, catalogue(old), "e", read)
        self.assertFalse(reads)
        self.plan.speakers.set_live(BOOTH, "")
        await library.read(BOOTH, self, catalogue(old), "e", read)
        self.assertEqual(library.versions(BOOTH), {"song": ("1", "Grace")})
        await library.read(BOOTH, self, catalogue(new), "e", read)
        self.assertFalse(library.versions(BOOTH))
        self.assertFalse(library.search(BOOTH, "Old"))
        with self.db:
            self.db.execute("DELETE FROM plan_access")
        await library.read(BOOTH, self, catalogue(old), "e", read)
        self.assertEqual(reads, ["song", "song"])

    async def test_bad_song_cannot_starve_next_batch_or_survive_restart_or_removal(self):
        library = self.plan.library
        songs = {str(i): song(str(i), "Hope", "1", "Line") for i in range(19)}
        bad = songs["0"]["presentation"]["groups"][0]["slides"][0]
        bad["lyricLanguages"] = {"source": "id"}
        snapshot = catalogue(*songs.values())
        calls = []

        async def read(ident, _):
            calls.append(ident)
            return songs[ident]

        self.assertTrue(await library.read(BOOTH, self, snapshot, "a", read))
        self.assertFalse(await library.read(BOOTH, self, snapshot, "a", read))
        self.assertEqual(calls, list(songs))
        self.assertEqual(len(library.versions(BOOTH)), 18)
        self.assertFalse(library.search("unpaired", "line"))
        # Same revision and title in a new core session cannot prove same lyrics.
        songs["1"] = song("1", "Hope", "1", "Replacement words")
        await library.read(BOOTH, self, catalogue(songs["1"]), "b", read)
        self.assertEqual(library.versions(BOOTH), {"1": ("1", "Hope")})
        self.assertFalse(library.search(BOOTH, "line"))
        self.assertEqual(library.search(BOOTH, "words")[0]["id"], "1")
        library.remember(BOOTH, catalogue(), "b")
        self.assertFalse(library.versions(BOOTH))

    async def test_pending_template_copy_uses_protected_fields_and_checks_source_and_pending_version(self):
        url = BASE + "/plans"
        segment = self.doc["segments"][0]
        segment["media"] = {"stageTimerSeconds": 120, "backgroundPath": "original.png"}
        segment["items"][0] = {"id": "talk", "cue": "original"}
        snapshot = {"templates": [self.doc], "planCategories": True, "planProtocol": 66}
        self.plan.library.remember(BOOTH, snapshot, "e")
        self.gateway.controls.clear()

        async def save(edit, token="", status=202):
            body = {"epoch": "e", "kind": "editRundown", "pendingToken": token,
                    "edit": {"id": "copy", "baseRevision": "0", **edit}}
            result = await self.client.post(url, headers=self.headers, json=body)
            self.assertEqual(result.status, status, await result.text())
            if result.status == 202:
                return await result.json()

        first = await save({"copyFrom": {"id": "service", "kind": "editTemplate", "revision": "1",
                                         "date": "2032-07-11", "name": "New service"}})
        draft = first["draft"]
        part = draft["segments"][0]
        part["media"] = {"stageTimerSeconds": None, "backgroundPath": "forged.png"}
        part["items"][0]["cue"] = "forged"
        second = await save({"replace": draft}, first["pendingToken"])
        draft = second["draft"] | {"name": "Evening"}
        await save({"replace": draft}, first["pendingToken"], 409)
        await save({"replace": draft}, second["pendingToken"])
        pending, = self.plan.ready_transfers({BOOTH})
        doc = self.plan.replay(pending, snapshot)["editRundown"]["replace"]
        self.assertEqual(doc["name"], "Evening")
        self.assertEqual(doc["segments"][0]["media"], {"backgroundPath": "original.png"})
        self.assertEqual(doc["segments"][0]["items"][0]["cue"], "original")
        segment["name"] = "Edited by operator"
        with self.assertRaises(web.HTTPConflict):
            self.plan.replay(pending, snapshot)
        self.assertEqual(self.writes, 0)

    async def test_exported_routes_assets_and_rollback(self):
        previous, expo = self.root / "previous", self.root / "expo"
        for bundle, name in ((previous, "old"), (expo, "expo")):
            (bundle/"_expo"/"static").mkdir(parents=True)
            (bundle/"index.html").write_text(name)
            (bundle/"myplan-sw.js").write_text(name+" worker")
            (bundle/"_expo"/"static"/"main.js").write_text(name+" bundle")
        current = self.root / "current"

        def switch(target):
            staged = self.root / "next"
            staged.symlink_to(target, target_is_directory=True)
            staged.replace(current)

        switch(previous)
        await self.stop()
        with patch.dict("os.environ", MP_PLAN_EXPO_DIR=str(current),
                        EXPO_PUBLIC_MYPLAN_SENTRY_DSN="https://publickey@errors.example.test/42"):
            await self.start()
        self.assertEqual(await (await self.client.get("/")).text(), "old")
        login = await self.client.post(API+"/otp/verify", headers=self.web, json=BODY)
        session = {"Cookie": COOKIE+"="+login.cookies[COOKIE].value}
        switch(expo)
        self.assertEqual((await self.client.get(API+"/me", headers=session)).status, 200)
        for route in ("/", "/?akses=superadmin", "/admin", "/rundowns?card=talk", "/templates", "/account"):
            reply = await self.client.get(route)
            self.assertEqual(await reply.text(), "expo")
            policy = reply.headers["Content-Security-Policy"]
            self.assertIn("frame-ancestors 'none'", policy)
            self.assertIn("connect-src 'self' https://errors.example.test/api/42/envelope/", policy)
            self.assertNotIn("publickey", policy)
        self.assertEqual(await (await self.client.get("/_expo/static/main.js")).text(), "expo bundle")
        self.assertEqual((await self.client.get("/plan/assets/old.js")).status, 404)
        for path in ("/_expo/static/.key", "/assets/private.map", "/plan/api/missing", "/missing"):
            self.assertEqual((await self.client.get(path)).status, 404)
        worker = await self.client.get("/myplan-sw.js")
        self.assertEqual(await worker.text(), "expo worker")
        self.assertEqual(worker.headers["Cache-Control"], "no-store")
        switch(self.root / "not-staged")
        for route in ("/", "/myplan-sw.js"):
            self.assertEqual((await self.client.get(route)).status, 503)
        self.assertEqual((await self.client.get(API+"/me", headers=session)).status, 200)
        switch(previous)
        self.assertEqual(await (await self.client.get("/_expo/static/main.js")).text(), "old bundle")
        self.assertEqual((await self.client.get(API+"/me", headers=session)).status, 200)
        self.assertEqual(await (await self.client.get("/myplan-sw.js")).text(), "old worker")
        fallback = await self.client.get("/rundowns")
        self.assertEqual(await fallback.text(), "old")
        self.assertIn("errors.example.test", fallback.headers["Content-Security-Policy"])
        self.assertEqual((await self.client.get(API+"/me", headers=self.headers)).status, 200)


class CardMerge(unittest.TestCase):
    def test_category_conflict_preserves_dependent_content_and_separate_note(self):
        def doc(**extra):
            return {"segments": [{"id": "s", "name": "Worship", "items": [
                {"id": "a", "libraryCategory": "Song", "placeholder": "Hope"} | extra]}]}
        draft = doc(libraryCategory="Liturgi", liturgyText="Amen")
        booth = doc(sungLanguage="en", operatorNote="Ready")
        merged, conflicts = merge_plan(doc(), draft, booth)
        conflict, = conflicts
        self.assertIn("Amen", conflict["draft"])
        self.assertIn("English", conflict["booth"])
        self.assertEqual(merged, booth)
        resolved, _ = merge_plan(doc(), draft, booth, {conflict["key"]: "draft"})
        self.assertEqual(resolved, doc(libraryCategory="Liturgi", liturgyText="Amen", sungLanguage="", operatorNote="Ready"))

    def test_implicit_fields_on_a_link_do_not_resurrect_a_deleted_card(self):
        seg = {"id": "s", "name": "Worship"}
        card = {"id": "c", "presentation": {"presentationId": "song", "name": "Hope"}}
        removed = {"segments": [seg | {"items": []}]}
        original = {"segments": [seg | {"items": [card]}]}
        pic = {"segments": [seg | {"items": [card | {"libraryCategory": "Song", "planningTitle": ""}]}]}
        self.assertEqual(merge_plan(original, pic, removed), (removed, []))
