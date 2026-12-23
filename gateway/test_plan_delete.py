"""A PIC deletes only what no operator has touched. For the rest the operator decides."""

import asyncio
import copy
import json

import test_plan_devices
from test_plan_devices import BASE, BOOTH


class DeleteRundown(test_plan_devices.PlanDeviceCase):
    protocol = 73

    async def asyncSetUp(self):
        await super().asyncSetUp()
        self.docs = {self.doc["id"]: self.doc}

    async def exchange(self, booth, client, action, **kwargs):
        snapshot = {"planProtocol": self.protocol, "planCategories": True, "rundowns": copy.deepcopy(list(self.docs.values()))}
        if not action:
            return snapshot, "e"
        edit = action(snapshot)["editRundown"]
        self.writes += 1
        revision = str(int(edit["baseRevision"]) + 1)
        if "delete" in edit:
            del self.docs[edit["id"]]
        else:
            self.docs[edit["id"]] = edit["replace"] | {"revision": revision}
        return {"done": {"id": edit["id"], "revision": revision}}, "e"

    async def save(self, doc, revision, headers=None, status=200):
        reply = await self.client.post(BASE+"/plans", headers=headers or self.headers, json={
            "epoch": "e", "kind": "editRundown", "edit": {"id": doc["id"], "baseRevision": revision, "replace": doc}})
        self.assertEqual(reply.status, status, await reply.text())
        return await reply.json()

    async def delete(self, document, revision):
        return await self.client.delete(f"{BASE}/rundowns/{document}", headers=self.headers | {"If-Match": f'"{revision}"'})

    async def removable(self):
        return (await (await self.client.get(BASE+"/plans", headers=self.headers)).json())["removable"]

    fresh = {"id": "copy", "name": "Wrong date", "segments": [{"id": "s", "name": "Opening", "items": [
        {"id": "card", "placeholder": "Welcome"}]}]}

    async def test_a_pic_deletes_an_untouched_rundown_until_the_operator_or_a_file_changes_it(self):
        self.assertEqual(await self.removable(), [])
        self.assertEqual((await self.delete("service", "1")).status, 409)
        await self.save(self.fresh, "0")
        await self.save(self.fresh | {"name": "Second PIC edit"}, "1")
        self.assertEqual(await self.removable(), ["copy"])
        self.assertEqual((await self.delete("copy", "1")).status, 409)

        with self.db:
            self.db.execute("INSERT INTO plan_assets VALUES ('a',?,'copy','card','b','n.pdf','application/pdf',1,'d',1)", (BOOTH,))
        self.assertEqual(await self.removable(), [])
        self.assertEqual((await self.delete("copy", "2")).status, 409)
        with self.db:
            self.db.execute("DELETE FROM plan_assets")

        # One operator edit ends it for good, also after later PIC edits.
        operator = self.docs["copy"]
        operator["revision"] = "3"
        self.assertEqual(await self.removable(), [])
        await self.save({k: v for k, v in operator.items() if k != "revision"}, "3")
        self.assertEqual(await self.removable(), [])
        self.assertEqual((await self.delete("copy", "4")).status, 409)

        await self.save(self.fresh | {"id": "mistake"}, "0")
        self.plan.speakers.set_live(BOOTH, "mistake")
        self.assertEqual((await self.delete("mistake", "1")).status, 423)
        self.plan.speakers.set_live(BOOTH, "")
        self.assertEqual((await self.delete("mistake", "1")).status, 200)
        self.assertNotIn("mistake", self.docs)
        self.assertFalse(self.db.execute("SELECT 1 FROM plan_authored WHERE document='mistake'").fetchone())
        self.assertEqual((await self.delete("mistake", "1")).status, 404)

    async def test_the_gateway_names_the_pic_who_asks_and_an_older_booth_gets_no_request(self):
        doc = copy.deepcopy(self.doc)
        await self.save(doc | {"deleteRequestedBy": "Somebody else"}, "1")
        self.assertEqual(self.docs["service"]["deleteRequestedBy"], "PIC one")
        self.member = "two"
        other = await self.login()
        await self.save(self.docs["service"] | {"name": "Renamed"}, "2", headers=other)
        self.assertEqual(self.docs["service"]["deleteRequestedBy"], "PIC one")
        await self.save(self.docs["service"] | {"deleteRequestedBy": ""}, "3")
        self.assertEqual(self.docs["service"]["deleteRequestedBy"], "")

        self.protocol = 72
        await self.save(self.docs["service"] | {"deleteRequestedBy": "PIC one"}, "4")
        self.assertNotIn("deleteRequestedBy", self.docs["service"])
        await self.save(self.fresh, "0")
        self.assertEqual(await self.removable(), [])
        self.assertEqual((await self.delete("copy", "1")).status, 409)

    async def test_a_request_waits_in_the_queue_and_a_copy_starts_without_it(self):
        with self.db:
            self.db.execute("INSERT INTO plan_snapshots VALUES (?,?,?)", (BOOTH, json.dumps(
                {"epoch": "e", "planProtocol": 73, "planCategories": True, "rundowns": [self.doc], "templates": []}), 1))
        self.gateway.controls.clear()
        await self.save(self.doc | {"deleteRequestedBy": "Somebody else"}, "1", status=202)
        self.assertNotIn("deleteRequestedBy", self.docs["service"])
        self.gateway.controls[BOOTH] = self
        self.plan.file_sync.wake.set()
        async with asyncio.timeout(10):
            while self.db.execute("SELECT 1 FROM plan_pending").fetchone():
                await asyncio.sleep(0.02)
        self.assertEqual(self.docs["service"]["deleteRequestedBy"], "PIC one")
        self.assertEqual(await self.removable(), [])

        copied = {"id": "next", "baseRevision": "0", "copyFrom": {
            "kind": "editRundown", "id": "service", "revision": "2", "name": "Next week", "date": "2027-01-03"}}
        reply = await self.client.post(BASE+"/plans", headers=self.headers,
                                       json={"epoch": "e", "kind": "editRundown", "edit": copied})
        self.assertEqual(reply.status, 200, await reply.text())
        self.assertFalse(self.docs["next"].get("deleteRequestedBy"))
        self.assertEqual(await self.removable(), ["next"])


for name in dir(test_plan_devices.PlanDeviceCase):
    if name.startswith("test_"):
        setattr(DeleteRundown, name, None)  # The base class runs its own cases.
