import asyncio
import hashlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from aiohttp.test_utils import TestClient, TestServer

from access import Gateway
from backup import BLOCK, DISK_MARGIN, STAGE_SECONDS
from myplan import MyPlan

BASE = "/agent/backup/"
BOOTH = "A" * 20
ENROLL = "b" * 40
NEW = "c" * 48


def digest(data):
    return hashlib.sha256(data).hexdigest()


class BackupTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.g = Gateway(Path(temp.name) / "store", "k"*40, ENROLL, "http://127.0.0.1")
        self.plan = MyPlan(self.g, "http://127.0.0.1", "http://127.0.0.1/api", "test")
        self.client = TestClient(TestServer(self.g.app(plan=self.plan)))
        await self.client.start_server()
        self.plan.origin = str(self.client.make_url("/")).rstrip("/")
        self.agent = {"X-Booth": BOOTH, "X-Machine": "M"*20, "Authorization": "Bearer " + "a"*48,
                      "X-Booth-Enrollment": ENROLL}
        self.new = {"X-Booth": BOOTH, "X-Machine": "N"*20, "X-New-Agent": NEW}
        self.status = await (await self.client.post(BASE+"status", headers=self.agent)).json()
        self.recover = {"Authorization": "Recovery "+self.status["code"]}
        self.dir = self.g.backups.root / BOOTH

    async def asyncTearDown(self):
        await self.client.close()
        self.g.db.close()

    async def stage(self, slot, *data):
        files = [{"target": "imports/media/"+str(i) if i else "library.gz",
                  "size": len(item), "parts": [digest(item)]} for i, item in enumerate(data)]
        result = await self.client.post(BASE+slot+"/stage", headers=self.agent, json={
            "version": 1, "mode": slot, "booth": BOOTH, "files": files})
        self.assertEqual(result.status, 200)
        info = await result.json()
        return info["revision"], set(info["missing"])

    async def upload(self, slot, revision, part, status=200, data=None):
        response = await self.client.put(BASE+slot+"/"+digest(part), data=data or part,
                                         headers=self.agent | {"If-Match": revision})
        self.assertEqual(response.status, status)

    async def commit(self, slot, revision, status=200):
        response = await self.client.post(BASE+slot+"/commit", headers=self.agent | {"If-Match": revision})
        self.assertEqual(response.status, status)
        if status == 200:
            return await response.json()

    async def test_independent_text_resume_and_replace_only_after_verified_commit(self):
        lib, first, second = b"lyrics", b"first", b"second"
        rev, _ = await self.stage("data", lib)
        await self.upload("data", rev, lib)
        await self.commit("data", rev)
        rev, missing = await self.stage("event", lib, first)
        self.assertEqual(missing, {digest(first)})
        await self.upload("event", rev, first)
        await self.commit("event", rev)
        rev2, _ = await self.stage("event", lib, second)
        await self.upload("event", rev2, second, 400, b"broken")
        await self.commit("event", rev2, 409)
        prior = await self.client.get(BASE+"event/"+digest(first), headers=self.recover | {"If-Match": rev})
        self.assertEqual(await prior.read(), first)
        await self.upload("event", rev2, second)
        self.assertEqual(await self.stage("event", lib, second), (rev2, set()))
        await self.commit("event", rev2)
        self.assertFalse((self.dir / digest(first)).exists())
        self.assertTrue((self.dir / digest(lib)).exists())
        self.assertEqual((await self.client.get(BASE+"data", headers=self.recover)).status, 200)

    async def test_zstd_requires_a_matching_manifest_and_retains_the_old_copy_until_commit(self):
        self.assertEqual(self.status["libraryVersion"], 2)
        previous = b"old library"
        old, _ = await self.stage("event", previous)
        await self.upload("event", old, previous)
        await self.commit("event", old)
        data = b"new library block"
        entry = {"target": "library.zst", "size": len(data), "parts": [digest(data)]}
        manifest = {"version": 2, "mode": "event", "booth": BOOTH, "files": [entry]}

        async def stage(**changes):
            return await self.client.post(BASE+"event/stage", headers=self.agent, json=manifest | changes)

        revision = (await (await stage()).json())["revision"]
        legacy = entry | {"target": "library.gz"}
        for invalid in ({"version": 1}, {"version": 3}, {"files": [legacy]}, {"files": [entry, legacy]},
                        {"files": [entry | {"size": 0, "parts": []}]},
                        {"files": [entry, entry | {"target": "imports/../library.gz"}]}):
            self.assertEqual((await stage(**invalid)).status, 400)
        await self.upload("event", revision, data, 400, b"broken")
        await self.commit("event", revision, 409)
        self.assertEqual((await (await self.client.get(BASE+"event", headers=self.recover)).json())["version"], 1)
        await self.upload("event", revision, data)
        await self.commit("event", revision)
        self.assertEqual(await (await self.client.get(BASE+"event", headers=self.recover)).json(), manifest)

    async def test_six_hours_start_at_commit_and_only_remove_unshared_blocks(self):
        lib, bank = b"active", b"full"
        with patch("backup.time") as clock:
            clock.time.return_value = 100
            event, _ = await self.stage("event", lib)
            await self.upload("event", event, lib)
            await self.commit("event", event)
            move, _ = await self.stage("move", lib, bank)
            await self.upload("move", move, bank)
            clock.time.return_value += 27000
            receipt = await self.commit("move", move)
            self.assertEqual(receipt["expires"], 27100 + 21600)
            clock.time.return_value = receipt["expires"] - 1
            self.assertEqual(receipt, await self.commit("move", move))
            self.assertEqual((await self.client.get(BASE+"move", headers=self.recover)).status, 200)
            self.assertEqual((await self.client.post(BASE+"move/stage", headers=self.agent,
                json={"version": 1, "booth": BOOTH, "mode": "move", "files": [
                    {"target": "library.gz", "size": len(lib), "parts": [digest(lib)]}]})).status, 409)
            clock.time.return_value += 1
            self.assertEqual((await self.client.get(BASE+"move", headers=self.recover)).status, 404)
            self.g.backups.expire()
            self.assertFalse((self.dir / digest(bank)).exists())
            self.assertTrue((self.dir / digest(lib)).exists())
            self.assertEqual((await self.client.get(BASE+"event", headers=self.recover)).status, 200)

    async def test_capacity_checks_all_pending_uploads_and_preserves_partial_copy(self):
        part, tail = b"one", b"two"
        with patch("backup.shutil.disk_usage") as usage:
            usage.return_value.free = DISK_MARGIN + 6
            rev, _ = await self.stage("move", part, tail)
            await self.upload("move", rev, part)
            usage.return_value.free -= len(part)
            # A block shared by two in-progress sets only needs space once.
            await self.stage("event", tail)
            for slot in ("move", "event", "data"):
                result = await self.client.post(BASE+slot+"/stage", headers=self.agent, json={
                    "version": 1, "mode": slot, "booth": BOOTH, "files": [
                        {"target": "library.gz", "size": 3, "parts": [digest(b"new")]}]})
                self.assertEqual(result.status, 507)
            self.assertEqual(await self.stage("move", part, tail), (rev, {digest(tail)}))
            self.assertEqual((self.dir / digest(part)).read_bytes(), part)

    async def test_lost_ack_can_be_probed_and_packed_bytes_require_negotiation(self):
        lib, media = b"lyrics", b"photo"*100
        rev, _ = await self.stage("move", lib, media)
        await self.upload("move", rev, lib)
        url = BASE+"move/"+digest(media)
        auth = self.agent | {"If-Match": rev}
        self.assertEqual((await self.client.head(url, headers=auth)).status, 200)
        packed = b"Lpacked"
        upload = auth | {"X-MP-Packed": digest(packed)}
        self.assertEqual((await self.client.put(url, headers=upload, data=packed+b"x")).status, 400)
        self.assertEqual((await self.client.put(url, headers=upload, data=packed)).status, 200)
        self.assertEqual((await self.client.head(url, headers=auth)).status, 204)
        self.assertEqual((await self.client.head(url, headers=auth | {"If-Match": "other"})).status, 409)
        receipt = await self.commit("move", rev)
        read = self.recover | {"If-Match": rev}
        self.assertEqual((await self.client.get(url, headers=read)).status, 406)
        res = await self.client.get(url, headers=read | {"X-MP-Packing": "1"})
        self.assertEqual(res.headers["X-MP-Packed"], digest(packed))
        self.assertEqual(await res.read(), packed)
        manifest = await self.client.get(BASE+"move", headers=read)
        self.assertEqual(int(manifest.headers["X-MP-Expires"]), receipt["expires"])

    async def test_only_inactive_staging_expires_after_a_day(self):
        with patch("backup.time") as clock:
            clock.time.return_value = 100
            rev, _ = await self.stage("move", b"first", b"second")
            clock.time.return_value += STAGE_SECONDS - 1
            await self.upload("move", rev, b"first")
            clock.time.return_value += STAGE_SECONDS - 1
            self.g.backups.expire()
            self.assertTrue((self.dir / digest(b"first")).exists())
            clock.time.return_value += 1
            self.g.backups.expire()
            self.assertFalse((self.dir / digest(b"first")).exists())
            await self.commit("move", rev, 409)

    async def test_large_cleanup_yields_and_rechecks_membership_before_deleting(self):
        keys = sorted(digest(str(i).encode()) for i in range(130))
        self.dir.mkdir(parents=True)
        for key in keys:
            (self.dir / key).write_bytes(b"block")
        self.g.db.executemany("INSERT INTO backup_files(booth,hash) VALUES (?,?)", ((BOOTH,k) for k in keys))
        self.g.backups.collect(BOOTH)
        self.assertEqual(len(list(self.dir.iterdir())), 2)
        self.g.db.execute("INSERT INTO backup_parts VALUES (?,?,?,?)", (BOOTH, "event", keys[-1], 5))
        await asyncio.sleep(0)
        self.assertEqual(list(self.dir.iterdir()), [self.dir / keys[-1]])

    async def test_claim_replaces_writer_and_codes_and_consumes_the_move(self):
        rev, _ = await self.stage("move", b"bank")
        await self.upload("move", rev, b"bank")
        await self.commit("move", rev)
        url = BASE + "move/claim"
        claim = self.recover | self.new
        self.assertEqual((await self.client.post(url, headers=claim)).status, 409)
        self.assertEqual((await self.client.post(url, headers=claim | {"If-Match": rev})).status, 200)
        self.assertEqual((await self.client.get(BASE+"move", headers=self.recover)).status, 401)
        self.assertEqual((await self.client.post(BASE+"status", headers=self.agent)).status, 403)
        updated = await self.client.post(BASE+"status", headers=self.new | {"Authorization": "Bearer "+NEW})
        info = await updated.json()
        self.assertNotEqual(info["code"], self.status["code"])
        self.assertNotIn("move", info["sets"])
        self.assertFalse((self.dir / digest(b"bank")).exists())

    async def test_local_handoff_is_single_use_and_machine_bound(self):
        stolen = self.agent | {"X-Machine": "Z"*20}
        self.assertEqual((await self.client.post(BASE+"status", headers=stolen)).status, 403)
        self.assertEqual((await self.client.post(BASE+"adopt", headers=self.new)).status, 403)
        headers = self.new | {"X-Handoff": self.status["handoff"]}
        self.assertEqual((await self.client.post(BASE+"adopt", headers=headers)).status, 200)
        self.assertEqual((await self.client.post(BASE+"adopt", headers=headers)).status, 403)

    async def test_only_current_superadmin_can_view_the_code(self):
        role = "super_admin"

        async def faith(method, path, **kwargs):
            if path == "/auth/login":
                return {"access_token": "a"*48}
            return {"id": "admin", "role": role, "is_active": True}
        self.plan.faith = faith
        url = "/plan/api/admin/recovery"
        headers = {"Origin": self.plan.origin}
        self.assertEqual((await self.client.get(url, headers=headers)).status, 401)
        login = await self.client.post("/plan/api/admin/session", headers=headers,
                                       json={"email": "user@example.test", "password": "test-only"})
        headers["Cookie"] = "myplan_admin="+login.cookies["myplan_admin"].value
        self.assertEqual((await (await self.client.get(url, headers=headers)).json())["booths"][0]["id"], BOOTH)
        response = await self.client.post(url+"/"+BOOTH, headers=headers)
        self.assertEqual((await response.json())["code"], self.status["code"])
        self.assertEqual(response.headers["Cache-Control"], "no-store")
        role = "staff"
        self.assertEqual((await self.client.post(url+"/"+BOOTH, headers=headers)).status, 403)
