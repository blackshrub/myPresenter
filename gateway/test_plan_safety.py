"""Reports remain separate from the plan, Live, other teams and user sessions."""

from unittest.mock import patch
import time

import test_plan_devices
from test_plan_devices import API, BASE, NATIVE


class TeamSafety(test_plan_devices.PlanDeviceCase):
    async def test_requires_agreement_and_filters_shared_text_before_enqueue(self):
        with self.db:
            self.db.execute("DELETE FROM plan_guidelines WHERE member='one'")
        async def me():
            return await (await self.client.get(API+"/me", headers=self.headers)).json()
        self.assertTrue((await me())["needsGuidelines"])
        request = self.client.post
        self.assertEqual((await request(BASE+"/plans", headers=self.headers, json=self.edit())).status, 428)
        for version in [True, None, "1", 2]:
            r = await request(API+"/guidelines", headers=self.headers, json={"version": version})
            self.assertEqual(r.status, 400)
        bad = self.headers | {"X-MyPlan-Account": "other"}
        self.assertEqual((await request(API+"/guidelines", headers=bad, json={"version": 1})).status, 401)
        self.assertTrue((await me())["needsGuidelines"])
        self.assertEqual((await request(API+"/guidelines", headers=self.headers, json={"version": 1})).status, 200)
        self.assertFalse((await me())["needsGuidelines"])
        for path, body in [
                ("/plans", self.edit("Go kill yourself")),
                ("/songs", {"presentation": {"id":"x", "name": "Kamu pantas ma\u200bti"}}),
                ("/lyrics", {"text": "https://www.pornhub.com/example"})]:
            r = await request(BASE+path, headers=self.headers, json=body)
            self.assertEqual(r.status, 422)
            self.assertIn("abusive language", await r.text())
        self.assertFalse(self.db.execute("SELECT 1 FROM plan_pending").fetchone())
        self.assertEqual(self.writes, 0)

    async def test_private_reports_require_an_active_admin_and_a_scoped_decision(self):
        report = API+"/reports"
        inbox = API+"/admin/reports"
        body = {"kind":"person","subject":"Team member","details":"Repeated threats", "name":"Spoofed"}
        for invalid in [{"subject":"  "}, {"details":"x"*1201}, {"kind":"unknown"}]:
            self.assertEqual((await self.client.post(report, headers=self.headers, json=body|invalid)).status, 400)
        for _ in range(2):
            self.assertEqual((await self.client.post(report, headers=self.headers, json=body)).status, 200)
        self.assertEqual((await self.client.get(inbox, headers=self.headers)).status, 401)
        admin = await self.client.post(API+"/admin/session", headers=NATIVE,
                                       json={"email":"admin@example.test","password":"abc"})
        auth = NATIVE | {"Authorization":"Bearer "+(await admin.json())["token"]}
        r = await self.client.get(inbox, headers=auth)
        self.assertEqual(r.headers["Cache-Control"], "no-store")
        entry, = await r.json()
        self.assertEqual(entry["name"], "PIC one")
        self.assertNotIn("reporter", entry)
        close = inbox+"/"+entry["id"]
        with self.db:
            self.db.execute("UPDATE plan_reports SET church='other'")
        self.assertEqual(await (await self.client.get(inbox, headers=auth)).json(), [])
        choice = {"outcome":"acted"}
        self.assertEqual((await self.client.post(close, headers=auth, json=choice)).status, 404)
        with self.db:
            self.db.execute("UPDATE plan_reports SET church='church'")
        self.assertEqual((await self.client.post(close, headers=self.headers, json=choice)).status, 401)
        self.assertEqual((await self.client.post(close, headers=auth, json={})).status, 400)
        self.assertEqual((await self.client.post(close, headers=auth, json=choice)).status, 200)
        self.assertEqual((await self.client.post(close, headers=auth, json=choice)).status, 404)
        self.assertEqual(await (await self.client.get(inbox, headers=auth)).json(), [])
        self.assertEqual(tuple(self.db.execute("SELECT actor,outcome FROM plan_reports").fetchone()), ("admin","acted"))
        with patch("plan_safety.time.time",return_value=time.time()+31*86400):
            self.plan.safety.cleanup()
        self.assertFalse(self.db.execute("SELECT 1 FROM plan_reports").fetchone())
        self.assertEqual(self.writes, 0)
