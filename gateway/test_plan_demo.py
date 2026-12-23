"""HTTP, identity, sample contents and revocation for both review accounts."""
import json
import time
from unittest.mock import AsyncMock

from aiohttp import web

import plan_demo
import test_plan_devices
from test_plan_devices import API, BASE, BOOTH, COOKIE, NATIVE


class Review(test_plan_devices.PlanDeviceCase):
    def create(self, slot):
        with self.db:
            pair = plan_demo.provision(self.db, self.gateway.key, self.plan.church, slot)
        return {"phone": "+62" + pair["number"], "otp": pair["code"]}

    async def enter(self, fields, native=True):
        headers = NATIVE if native else self.web
        reply = await self.client.post(API+"/otp/verify", headers=headers, json=fields)
        self.assertEqual(reply.status, 200)
        result = await reply.json()
        self.assertEqual(result["name"], "Demo planner")
        if native:
            self.assertNotIn("Set-Cookie", reply.headers)
            headers = NATIVE | {"Authorization": "Bearer " + result["token"]}
        else:
            self.assertNotIn("token", result)
            headers = self.web | {"Cookie": COOKIE+"="+reply.cookies[COOKIE].value}
        accepted = await self.client.post(API+"/guidelines", headers=headers, json={"version": 1})
        self.assertEqual(accepted.status, 200)
        booths = await self.client.get(API+"/booths", headers=headers)
        booth, = await booths.json()
        self.assertFalse(booth["online"])
        self.assertEqual(booth["name"], "Hope Chapel · Demo")
        return headers, API+"/booths/"+booth["id"]

    async def test_real_editor_private_workspace_without_dispatch_and_persistent_login(self):
        apple = self.create("apple")
        google = self.create("google")
        self.plan.faith = AsyncMock(side_effect=AssertionError("No external login for an alias"))
        for prefix, via in [("0", "sms"), ("62", "whatsapp"), ("+62", "sms")]:
            send = await self.client.post(API+"/otp/send", headers=NATIVE, json={
                "phone": prefix + apple["phone"][3:], "channel": via})
            self.assertEqual(await send.json(), {"sent": True, "channel": via})
        self.assertEqual((await self.client.post(API+"/otp/verify", headers=NATIVE,
                          json=apple | {"otp": "0000"})).status, 403)
        a, path = await self.enter(apple)
        g, other = await self.enter(google, False)
        self.assertNotEqual(path, other)
        data = await (await self.client.get(path+"/plans", headers=a)).json()
        service, = data["rundowns"]
        self.assertEqual(service["name"], "Sunday Worship")
        self.assertTrue(data["presentations"][0]["savedLyrics"])
        self.assertFalse(data["confirmed"])
        self.assertTrue(data["templates"])
        saved = await self.client.post(path+"/plans", headers=a, json={
            "kind": "editRundown", "epoch": data["epoch"], "edit": {"id": service["id"],
            "baseRevision": "1", "replace": service | {"name": "My service"}}})
        self.assertEqual(saved.status, 202, await saved.text())
        self.assertTrue((await saved.json())["queued"])
        self.assertEqual((await (await self.client.get(other+"/plans", headers=g)).json())["pending"], [])
        self.assertEqual((await self.client.delete(API+"/me", headers=a)).status, 200)
        self.assertEqual((await self.client.get(API+"/me", headers=a)).status, 401)
        self.plan.faith.assert_not_awaited()
        await self.stop()
        await self.start()
        h, same = await self.enter(apple)
        self.assertEqual(same, path)
        pending, = (await (await self.client.get(same+"/plans", headers=h)).json())["pending"]
        self.assertEqual(pending["draft"]["name"], "My service")
        self.assertEqual(self.writes, 0)

    async def test_no_cross_workspace_files_sessions_or_pairing_even_with_correct_credentials(self):
        a, path = await self.enter(self.create("apple"))
        g, other = await self.enter(self.create("google"), False)
        for headers, denied in [(a, BASE), (a, other), (g, path), (self.headers, path)]:
            for resource in ["/plans", "/events", "/attachments", "/songs/morning",
                             "/documents/service/items/talk/attachments/" + "a"*32, "/originals/"+"b"*32]:
                r = await self.client.get(denied+resource, headers=headers)
                self.assertEqual(r.status, 404, resource)
            self.assertEqual((await self.client.patch(denied, headers=headers, json={"alias": "Wrong"})).status, 404)
        pin = "67543212"
        with self.db:
            self.db.execute("UPDATE booths SET passcode=? WHERE id=?", (self.gateway.digest("code", BOOTH, pin), BOOTH))
            # Even a stale pairing cannot widen the demo's permitted scope.
            member = self.db.execute("SELECT '!'||booth FROM plan_demo WHERE slot='apple'").fetchone()[0]
            self.db.execute("INSERT INTO pairings(account,booth) VALUES (?,?)", ("church:"+member, BOOTH))
        self.assertEqual((await self.client.post(API+"/booths", headers=a,
                         json={"accessId": BOOTH, "passcode": pin})).status, 403)
        self.assertEqual((await self.client.get(BASE+"/plans", headers=a)).status, 404)
        self.assertEqual(len(await (await self.client.get(API+"/booths", headers=a)).json()), 1)
        self.assertEqual((await self.client.get(API+"/admin/session", headers=a)).status, 401)
        self.assertEqual(self.writes, 0)

    async def test_expiry_revocation_and_reuse_are_scoped(self):
        alias = self.create("google")
        a, _ = await self.enter(alias)
        b, _ = await self.enter(alias, False)
        me = await (await self.client.get(API+"/me", headers=a)).json()
        self.assertGreater(me["expires"], int(time.time()))
        expires, = self.db.execute("SELECT expires FROM plan_sessions WHERE token=?",
                                   (self.gateway.digest("pic-device", "church", a["Authorization"][7:]),)).fetchone()
        self.assertEqual(expires, me["expires"])
        with self.db:
            self.db.execute("UPDATE plan_sessions SET expires=1 WHERE member LIKE '!demo%'")
        self.assertEqual((await self.client.get(API+"/me", headers=b)).status, 401)
        fresh, _ = await self.enter(alias)
        with self.db:
            plan_demo.revoke(self.db, "church", "google")
        self.assertEqual((await self.client.get(API+"/me", headers=fresh)).status, 401)
        self.plan.faith = AsyncMock(side_effect=AssertionError("Retired alias must stay silent"))
        self.assertEqual((await self.client.post(API+"/otp/send", headers=NATIVE, json=alias)).status, 200)
        self.assertEqual((await self.client.post(API+"/otp/verify", headers=NATIVE, json=alias)).status, 403)
        self.plan.faith.assert_not_awaited()
        self.assertEqual((await self.client.get(API+"/me", headers=self.headers)).status, 200)

    async def test_no_default_demo_code_and_no_login_as_a_member(self):
        alias = self.create("apple")
        regular = {"phone": "08000123456789", "otp": alias["otp"]}
        if regular["phone"][1:] == alias["phone"][3:]:
            regular["phone"] = "08000123456788"
        self.plan.faith = AsyncMock(side_effect=web.HTTPForbidden())
        self.assertEqual((await self.client.post(API+"/otp/verify", headers=NATIVE, json=regular)).status, 403)
        self.plan.faith.assert_awaited_once()
        self.member = self.db.execute("SELECT '!'||booth FROM plan_demo WHERE slot='apple'").fetchone()[0]
        self.plan.faith = self.faith
        self.assertEqual((await self.client.post(API+"/otp/verify", headers=NATIVE, json=regular)).status, 403)
        wrong = alias | {"otp": "0000"}
        for _ in range(8):
            self.assertEqual((await self.client.post(API+"/otp/verify", headers=NATIVE, json=wrong)).status, 403)
        self.assertEqual((await self.client.post(API+"/otp/verify", headers=NATIVE, json=alias)).status, 429)
        self.assertNotIn(alias["phone"][3:], json.dumps([dict(r) for r in self.db.execute("SELECT * FROM plan_demo")]))
