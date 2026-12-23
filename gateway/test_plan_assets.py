import asyncio
import hashlib
import io
import json
import secrets
import shutil
import subprocess
import tempfile
import time
import unittest
import zipfile
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch
from urllib.parse import quote, unquote

from aiohttp import ClientSession, CookieJar, web
from aiohttp.test_utils import TestClient, TestServer

from access import COOKIE as WEB_COOKIE, Gateway, Grant
from myplan import COOKIE, MyPlan
from slide_order import deck_id


class AttachmentsTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "test.db"
        self.secret = secrets.token_urlsafe(33)
        self.enrollment = secrets.token_urlsafe(33)
        self.session = secrets.token_urlsafe(32)
        self.agent = secrets.token_urlsafe(32)
        self.booth, self.other = "TESTBOOTHDATA", "SECONDTESTPC"
        self.base = f"/plan/api/booths/{self.booth}/documents/service/items/notice/attachments"
        await self.start()
        for booth in (self.booth, self.other):
            self.gateway.db.execute("INSERT INTO booths VALUES (?,?,?,?,?,?)", (
                booth, self.gateway.digest("agent", booth, self.agent), "", booth, 1, 123,
            ))
            self.gateway.db.execute("INSERT INTO pairings(account,booth) VALUES (?,?)", ("gkbj:pic", booth))
            self.gateway.db.execute("INSERT INTO plan_snapshots VALUES (?,?,?)", (booth, json.dumps({
                "templates": [],
                "rundowns": [{"id": "service", "segments": [{"id": "talk", "items": [{"id": "notice"}]}]}],
                "presentations": [],
            }), 100))
        self.gateway.db.execute("INSERT INTO plan_access VALUES (?,?)", ("gkbj", "pic"))
        self.gateway.db.execute("INSERT INTO plan_guidelines VALUES ('gkbj','pic',1,1)")
        self.gateway.db.execute("INSERT INTO plan_sessions VALUES (?,?,?,?,?)", (
            self.gateway.digest("pic", "gkbj", self.session), "gkbj", "pic", "PIC", int(time.time()) + 600,
        ))
        self.gateway.db.commit()

    async def start(self):
        self.gateway = Gateway(self.path, self.secret, self.enrollment, "http://127.0.0.1")
        self.plan = MyPlan(self.gateway, "http://127.0.0.1", "http://127.0.0.1/api", "gkbj")
        self.client = TestClient(TestServer(self.gateway.app(plan=self.plan)), cookie_jar=CookieJar(unsafe=True))
        await self.client.start_server()
        self.origin = str(self.client.make_url("/")).rstrip("/")
        self.plan.origin = self.origin

    async def asyncTearDown(self):
        await self.client.close()
        self.gateway.db.close()

    def pic(self, **headers):
        return {"Origin": self.origin, "Cookie": f"{COOKIE}={self.session}", **headers}

    async def upload(self, body, name, *, route=None, method="POST", status=201, **headers):
        async with self.client.request(method, route or self.base, data=body,
                                       headers=self.pic(**{"X-File-Name": quote(name), **headers})) as response:
            self.assertEqual(response.status, status, await response.text())
            return await response.json() if status < 300 else None

    async def speaker(self):
        self.gateway.origin = self.origin
        route = self.base.removesuffix("attachments") + "speaker"
        self.assertEqual((await self.client.post(route, headers=self.pic())).status, 409)
        item = {"id":"notice", "libraryCategory":"PPT", "placeholder":"Sermon"}
        self.snapshot = {"rundowns":[{"id":"service", "segments":[{"id":"talk", "items":[item]}]}]}
        with self.gateway.db:
            self.gateway.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?",
                                    (json.dumps(self.snapshot), self.booth))
        invite = await (await self.client.post(route, headers=self.pic())).json()
        self.assertEqual((await (await self.client.post(route, headers=self.pic())).json()), invite)
        self.assertRegex(invite["code"], "^[a-z][0-9]{3}$")
        self.assertEqual(invite["url"], self.origin + "/" + invite["code"])
        path = "/remote/speaker/" + invite["code"]
        paired = await self.client.post(path+"/device", headers={"Origin":self.origin})
        self.assertEqual(paired.status, 200, await paired.text())
        return route, invite["code"], path

    async def test_guest_canva_validation_and_live_cancellation(self):
        _, code, path = await self.speaker()
        blocked = asyncio.Event()
        async def preparing(booth, link, progress):
            self.assertEqual(booth, self.booth)
            progress.update(completed=1, total=6)
            blocked.set()
            await asyncio.Future()

        async def post(link):
            async with self.client.post(path + "/link", json={"link":link}, headers={"Origin":self.origin}) as result:
                return result.status

        with patch.object(self.plan.canva, "available", return_value=True), patch.object(
                self.plan.canva, "prepare", preparing):
            self.assertEqual(await post("https://www.canva.com/design/id/share/edit"), 400)
            self.assertEqual(await post("https://canva.link/example123"), 202)
            await asyncio.wait_for(blocked.wait(), 2)
            task = self.plan.speakers.jobs[code]["task"]
            self.assertEqual((await (await self.client.get(path)).json())["preparing"]["completed"], 1)
            self.plan.speakers.set_live(self.booth, "service")
            with self.assertRaises(asyncio.CancelledError):
                await task
            status = await (await self.client.get(path)).json()
            self.assertTrue(status["locked"])
            self.assertNotIn("preparing", status)
            self.assertNotIn("canva", status)

    async def test_speaker_waits_for_their_card_and_stays_locked_through_a_reconnect(self):
        route, code, path = await self.speaker()
        origin = {"Origin":self.origin}
        profile = {"name":"Booth", "passcode":"05315320", "enabled":True}
        self.assertIn("data-speaker", await (await self.client.get("/"+code)).text())
        async def timer(status):
            async with self.client.post(path+"/options", headers=origin, json={"minutes":40}) as result:
                self.assertEqual(result.status, status, await result.text())

        async def connect():
            ws = await self.client.ws_connect("/remote/step", headers=origin)
            await ws.send_str(code+" "+secrets.token_hex(16))
            return ws

        await timer(200)
        self.assertEqual(self.plan.speakers.for_pic(self.booth)[0]["minutes"], 40)
        phone = await connect()
        self.assertEqual(await phone.receive_json(timeout=2), {"standby":True,"locked":False})
        async with self.client.ws_connect(f"/agent/control/{self.booth}",
                                          headers={"Authorization":"Bearer "+self.agent}) as control:
            await control.send_json(profile | {"liveRundown":"other"})
            self.assertEqual((await control.receive_json(timeout=2))["speakerLinks"], [])
            await timer(200)
            await control.send_json(profile | {"liveRundown":"service"})
            self.assertEqual((await control.receive_json(timeout=2))["speakerLinks"], [["service","notice",code]])
            self.assertEqual(await phone.receive_json(timeout=2), {"standby":True,"locked":True,"stale":True})
            await timer(409)
            for action in ("file","link"):
                self.assertEqual((await self.client.post(path+"/"+action, headers=origin)).status,409)
            visit = secrets.token_hex(32)
            event = dict(event="phone", digest=visit, body="open speaker")
            await control.send_json(event | {"card":["service","different"]})
            await control.send_json(profile | {"liveRundown":"service"})
            self.assertEqual((await control.receive_json(timeout=2))["event"], "state")
            self.assertNotIn(self.booth, self.gateway.remote.rooms)
            await control.send_json(event | {"card":["service","notice"]})
            self.assertEqual((await control.receive_json(timeout=2))["body"], "join")
            position = dict(page=1, pages=6, seq=7, next=True)
            await control.send_json(event | {"body":json.dumps(position)})
            self.assertEqual(await phone.receive_json(timeout=2), position)
            await phone.send_str("next 7")
            self.assertEqual((await control.receive_json(timeout=2))["body"], "next 7")
            await control.send_json(event | {"body":"stop"})
            await phone.receive(timeout=2)
            self.assertEqual(phone.close_code,1012)
        await timer(409)
        self.assertTrue((await (await self.client.get(path)).json())["locked"])
        phone = await connect()
        self.assertTrue((await phone.receive_json(timeout=2))["locked"])
        self.plan.speakers.set_live(self.booth, "")
        self.assertFalse((await phone.receive_json(timeout=2))["locked"])
        await timer(200)
        self.assertEqual((await self.client.delete(route,headers=self.pic(**{"If-Match":code}))).status,200)
        await phone.receive(timeout=2)
        self.assertEqual(phone.close_code,1008)
        await timer(404)
        self.assertNotEqual((await (await self.client.post(route,headers=self.pic())).json())["code"],code)


    async def test_transition_uses_the_confirmed_image_batch_not_upload_order(self):
        checks = self.plan.rehearsal
        images = [dict(id=str(n)*32, version=str(n)*32, blob=str(n)*32, item="notice",
                       document="service", name=name+".png", mime="image/png")
                  for n, name in enumerate(("slide10","slide2","slide1"),1)]
        self.assertEqual(checks.image_order(self.booth,deck_id(images[::-1]),images), images[::-1])
        chosen = [images[2], images[0]]
        deck = deck_id(chosen)
        self.assertFalse(checks.image_order(self.booth,deck,images))
        clip, vid = "4"*32, "5"*32
        movie = dict(id=clip, version=vid, item="notice", document="service", name="Film.mp4", mime="video/mp4")
        with self.plan.db as db:
            db.execute("INSERT INTO plan_image_decks VALUES (?,?,?)", (self.booth,deck,
                       json.dumps([f["version"] for f in chosen])))
            for f in [*images,movie]:
                blob = f["version"]
                db.execute("INSERT INTO plan_assets VALUES (?,?,?,?,?,?,?,?,?,?)",
                           (f["id"], self.booth, "service", "notice", blob, f["name"], f["mime"],42,blob*2,12))
                report = {"state":"ok","pages":1,"proofs":[blob]}
                db.execute("INSERT INTO plan_rehearsal VALUES (?,?,?,?)",(blob,self.booth,blob*2,json.dumps(report)))
        cards = [
            {"id":"notice","sequenceId":"talk","presentation":{"presentationId":deck,
                "slideRange":{"lastSlideId":deck+"-s1"}}},
            {"id":f"myplan-{clip}-{vid}","sequenceId":"talk","media":{"name":"Film","path":"test.mp4","standalone":True}},
            {"id":"next","sequenceId":"talk","presentation":{"presentationId":deck,
                "slideRange":{"firstSlideId":deck+"-s2"}}}]
        doc = {"id":"service","revision":"4","segments":[{"id":"g","items":cards}]}
        result, = checks.joins(self.booth,doc,[*images,movie],[])
        self.assertEqual([result[p]["version"] for p in ("before","after")],[f["version"] for f in chosen])
        self.assertEqual([(result[p]["n"],result[p]["slide"]) for p in ("before","after")],[(1,1),(1,2)])
        checks.purge(chosen[1]["version"])
        self.assertFalse(checks.joins(self.booth,doc,[*images,movie],[]))
        self.assertFalse(db.execute("SELECT 1 FROM plan_image_decks WHERE deck=?", (deck,)).fetchone())

    async def test_transition_reuses_only_the_confirmed_edges_and_rejects_old_acknowledgements(self):
        from rehearsal import changes
        from slide_order import match_pages, revised
        before = list("12345x6")
        after = list("1234ABC5x6")
        self.assertEqual(changes(before, after)["added"], 3)
        self.assertEqual(match_pages(before,after)[5],8)
        self.assertNotIn(2,match_pages(list("x5yx5y"), list("x5yx5y")))
        self.assertEqual(match_pages(list("p5qx5z"),list("ap5qx5z"))[2],3)
        video = {"id":"film","media":{"name":"Story"}}
        pieces = [{"page":n} for n in range(1,7)]
        pieces.insert(5,{"clip":video})
        order, missing = revised(pieces,[{"page":n,"enabled":True} for n in range(1,10)],
                                  match_pages(list("123456"),list("1234ABC56")), {})
        self.assertFalse(missing)
        self.assertEqual([p.get("page","film") for p in order][-3:],[8,"film",9])
        asset, version = "1"*32, "2"*32
        clip, vid = "3"*32, "4"*32
        deck = f"plan-deck-{asset}-{version}"
        placed = f"myplan-{clip}-{vid}"
        cards = [
            {"id":"notice","sequenceId":"talk","presentation":{"presentationId":deck,
                "slideRange":{"lastSlideId":deck+"-s2-b1"}}},
            {"id":placed,"sequenceId":"talk","media":{"name":"Test","path":"test.mp4","standalone":True,
                 "playback":{"startMs":500,"endMs":6500,"onEnd":"MEDIA_END_NEXT"}}},
            {"id":"second","sequenceId":"talk","presentation":{"presentationId":deck,
                "slideRange":{"firstSlideId":deck+"-s3"}}}]
        doc = {"id":"service","revision":"7","segments":[{"id":"g","items":cards}]}
        db, checks = self.plan.db,self.plan.rehearsal
        pages = {"state":"ok","pages":3,"steps":4,"clips":0,"warnings":[],
                 "builds":[[False],[False,False],[False]],"proofs":["A","B","C"]}
        with db:
            for key,blob,name,mime,report in [(asset,version,"Talk.pptx","application/pptx",pages),
                                               (clip,vid,"Test.mp4","video/mp4",
                                                {"state":"ok","pages":0,"steps":0,"clips":1,"warnings":[]})]:
                db.execute("INSERT INTO plan_assets VALUES (?,?,?,?,?,?,?,?,?,?)",
                           (key,self.booth,"service","notice",blob,name,mime,42,blob*2,12))
                db.execute("INSERT INTO plan_rehearsal VALUES (?,?,?,?)",(blob,self.booth,blob*2,json.dumps(report)))
            db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?",(json.dumps({"rundowns":[doc]}),self.booth))
        def preview():
            return checks.joins(self.booth,doc,self.plan.assets.shelf(self.booth),[])[0]
        item = preview()
        self.assertEqual((item["before"]["n"],item["before"]["step"],item["after"]["step"]),(2,2,1))
        self.assertTrue(item["auto"])
        self.assertFalse(checks.joins(self.booth,doc,self.plan.assets.shelf(self.booth),
                                     [{"document":"service","item":"notice","target":"replacement","assigned":False}]))
        cards[1]["media"]["playback"]["onEnd"] = "MEDIA_END_LOOP"
        self.assertTrue(preview()["loop"])
        cards[1]["media"]["playback"]["onEnd"] = "MEDIA_END_NEXT"
        endpoint = self.base.split("/items/")[0]+"/transition"
        async def confirm(token):
            return (await self.client.post(endpoint,headers=self.pic(),json={"token":token})).status
        def visible():
            report = checks.rundowns(self.booth, {"rundowns":[doc]}, [], self.plan.assets.shelf(self.booth), [])
            return report["service"]["joins"]
        with db:
            db.execute("""INSERT INTO plan_pending(booth,document,kind,account,base,edit,updated)
                          VALUES (?, 'service', 'editRundown', 'another-pic', '', '{}', 0)""", (self.booth,))
        self.assertFalse(visible())
        self.assertEqual(await confirm(item["token"]),409)
        with db:
            db.execute("UPDATE plan_pending SET kind='editTemplate' WHERE booth=?", (self.booth,))
        self.assertEqual(visible()[0]["token"], item["token"])
        self.assertEqual(await confirm(item["token"]),200)
        self.assertTrue(preview()["watched"])
        pages["proofs"][0] = "different opening"
        db.execute("UPDATE plan_rehearsal SET report=? WHERE version=?",(json.dumps(pages),version))
        self.assertTrue(preview()["watched"])
        pages["proofs"][1] = "same poster, new audio"
        db.execute("UPDATE plan_rehearsal SET report=? WHERE version=?",(json.dumps(pages),version))
        self.assertIsNone(preview()["watched"])
        self.assertEqual(await confirm(item["token"]),409)
        replacement = preview()
        self.assertEqual(await confirm(replacement["token"]),200)
        cards[1]["media"]["playback"]["endMs"] = 6100
        self.assertIsNone(preview()["watched"])
        self.assertFalse(checks.joins(self.other,doc,self.plan.assets.shelf(self.booth),[]))

    async def test_desktop_and_myplan_share_one_invitation_through_end_live(self):
        self.gateway.origin = self.origin
        snapshot = {"rundowns":[{"id":"service", "name":"Sunday", "segments":[{"id":"talk", "items":[
            {"id":"notice", "libraryCategory":"PPT", "presentation":{"presentationId":"slides"}}]}]}]}
        self.plan.library.remember(self.booth, snapshot, "epoch")
        profile = dict(name="Booth", passcode="05315320", enabled=True)
        source = hashlib.sha256(b"presentation:slides").hexdigest()
        async with self.client.ws_connect("/agent/control/"+self.booth,
                headers={"Authorization":"Bearer "+self.agent}) as booth:
            await booth.send_json(profile)
            await booth.send_json(dict(event="canva_code", source=source, presentation="slides"))
            while (reply := await booth.receive_json(timeout=2)).get("event") != "canva_code":
                pass
            code = reply["code"]
            path = "/remote/speaker/"+code
            route = self.base.removesuffix("attachments")+"speaker"
            web_headers = {"Origin":self.origin}
            native = {**web_headers, "Authorization":"Bearer "+secrets.token_hex(32)}
            sockets = []
            for headers in (web_headers, native):
                event = await (await self.client.post(path+"/device", headers=headers)).json()
                self.assertNotIn("presentation", event)
                self.assertEqual(event["name"], "Sunday")
                self.assertFalse(event["locked"])
                self.assertEqual((await self.client.post(path+"/options", headers=headers, json={"minutes":10})).status, 200)
                ws = await self.client.ws_connect("/remote/step", headers=headers)
                self.addAsyncCleanup(ws.close)
                await ws.send_str(code+" "+secrets.token_hex(16))
                self.assertFalse((await ws.receive_json(timeout=2))["locked"])
                sockets.append(ws)
            self.assertEqual((await (await self.client.post(route, headers=self.pic())).json())["code"], code)
            image = (Path(__file__).resolve().parents[1]/"ui/test/fixtures/media-poster.jpg").read_bytes()
            async def upload():
                return (await self.client.post(path+"/file", headers={**native, "X-File-Name":"page.jpg"}, data=image)).status
            for live in ("service", "", "service", ""):
                await booth.send_json({**profile, "liveRundown":live})
                for ws in sockets:
                    self.assertEqual((await ws.receive_json(timeout=2))["locked"], bool(live))
                if live:
                    self.assertEqual(await upload(), 409)
            with patch.object(self.gateway, "plan_exchange", AsyncMock(return_value=(snapshot, None))):
                self.assertEqual(await upload(), 201)
            for headers in (web_headers, native):
                saved, = await (await self.client.get("/remote/speaker/events", headers=headers)).json()
                self.assertTrue(saved["finished"])
                self.assertFalse(saved["locked"])
                self.assertEqual(saved["code"], code)

    async def test_myplan_first_reuses_code_and_booth_reconnect_does_not_renew_or_restore_it(self):
        route, code, path = await self.speaker()
        card = self.snapshot["rundowns"][0]["segments"][0]["items"][0]
        card["presentation"] = {"presentationId":"deck"}
        self.plan.library.remember(self.booth, self.snapshot, "epoch")
        remote = self.gateway.remote
        source = secrets.token_hex(32)
        self.assertEqual(remote.register(self.booth, source, "deck"), code)
        self.assertEqual(remote.lookup(self.booth, source), code)
        self.assertEqual(self.gateway.db.execute("SELECT count(*) FROM canva_remotes").fetchone()[0], 1)
        self.assertNotEqual(remote.register(self.other, source, "deck"), code)
        with self.gateway.db:
            self.gateway.db.execute("UPDATE speaker_codes SET expires=0 WHERE code=?", (code,))
        self.assertEqual(remote.register(self.booth, source, "deck"), code)
        headers = {"Origin":self.origin, "Authorization":"Bearer "+secrets.token_hex(32)}
        self.assertEqual((await self.client.post(path+"/device", headers=headers)).status, 404)
        self.assertEqual((await self.client.get(path)).status, 200)
        self.assertEqual((await self.client.delete(route, headers=self.pic(**{"If-Match":code}))).status, 200)
        self.assertNotEqual(remote.register(self.booth, source, "deck"), code)
        self.assertEqual((await self.client.post(path+"/device", headers=headers)).status, 404)
        self.assertEqual((await self.client.get(path)).status, 404)

    async def test_booth_before_snapshot_promotes_existing_pair_on_the_same_socket(self):
        self.gateway.origin = self.origin
        remote = self.gateway.remote
        source = secrets.token_hex(32)
        code = remote.register(self.booth, source, "deck")
        headers = {"Origin":self.origin}
        path = "/remote/speaker/"+code
        event = await (await self.client.post(path+"/device", headers=headers)).json()
        self.assertTrue(event["presentation"])
        async with self.client.ws_connect("/remote/step", headers=headers) as ws:
            await ws.send_str(code+" "+secrets.token_hex(16))
            self.assertTrue((await ws.receive_json(timeout=2))["locked"])
            doc = {"id":"service", "name":"Sunday", "segments":[{"id":"talk", "items":[
                {"id":"notice", "libraryCategory":"PPT", "presentation":{"presentationId":"deck"}}]}]}
            self.plan.library.remember(self.booth, {"rundowns":[doc]}, "epoch")
            self.assertFalse((await ws.receive_json(timeout=2))["locked"])
            self.assertEqual((await self.client.get(path)).status, 200)
            saved, = await (await self.client.get("/remote/speaker/events")).json()
            self.assertEqual(saved["name"], "Sunday")
            self.assertNotIn("presentation", saved)
            self.plan.library.remember(self.booth, {"rundowns":[doc, {**doc, "id":"other"}]}, "epoch")
            self.assertFalse(remote.register(self.booth, source, "deck"))
            self.assertFalse(self.plan.speakers.alias(self.booth, ["other","notice"]))

    async def test_reused_deck_has_no_upload_destination_and_follows_live_for_web_and_native(self):
        self.gateway.origin = self.origin
        remote, speakers = self.gateway.remote, self.plan.speakers
        source = secrets.token_hex(32)
        code = remote.assign(self.booth, source)
        path = "/remote/speaker/" + code
        listing = "/remote/speaker/events"
        self.assertIn("data-speaker hidden", await (await self.client.get("/"+code.upper())).text())
        doc = {"id":"service", "revision":"9", "name":"Sunday", "segments":[
            {"id":"songs", "name":"Pujian", "items":[
                {"id":"one", "libraryCategory":"Song", "presentation":{"name":"Private until active"}},
                {"id":"two", "libraryCategory":"Song", "presentation":{"name":"Current song"}}]},
            {"id":"talk", "name":"Firman", "items":[
                {"id":"notice", "libraryCategory":"PPT","presentation":{"presentationId":"canva-test"}}]}]}
        def remember():
            with self.gateway.db:
                self.gateway.db.execute("INSERT OR REPLACE INTO plan_snapshots VALUES (?,?,?)",
                                        (self.booth,json.dumps({"rundowns":[doc, {**doc, "id":"other"}]}),100))
        remember()
        speakers.set_live(self.booth, "service")
        speakers.service(self.booth, dict(document="service", revision="9", run=1, segment="songs",
                          item="two", second=1234, elapsed=4, skipped=[]))
        web_headers = {"Origin":self.origin}
        native = {**web_headers, "Authorization":"Bearer " + secrets.token_hex(32)}
        # An unrelated code from the same booth cannot see the service.
        remote.bind(self.other, code, "canva-test")
        response = await self.client.post(path+"/device", headers=web_headers)
        self.assertEqual((await response.json())["segments"], [])
        self.assertEqual(remote.register(self.booth, source, "canva-test"), code)
        for headers in (web_headers, native):
            response = await self.client.post(path+"/device", headers=headers)
            event = await response.json()
            self.assertTrue(event["presentation"])
            self.assertNotIn("kind", event)
            self.assertEqual(event["name"], "Sunday")
            self.assertEqual([s["mine"] for s in event["segments"]], [False, True])
            self.assertEqual(await (await self.client.get(listing, headers=headers)).json(), [event])
            self.assertEqual((await self.client.get(path, headers=headers)).status, 404)
            self.assertEqual((await self.client.post(path+"/options", headers=headers, json={"minutes":5})).status, 404)
            ws = await self.client.ws_connect("/remote/step", headers=headers)
            await ws.send_str(code+" "+secrets.token_hex(16))
            state = await ws.receive_json(timeout=2)
            self.assertTrue(state["standby"] and state["locked"])
            self.assertEqual((state["current"], state["before"]), (0,0))
            self.assertEqual(state["progress"], dict(kind="song", title="Current song", number=2, total=2))
            self.assertNotIn("Private until active", str(state))
            await ws.close()
        self.assertEqual((await self.client.delete(path+"/device", headers=native)).status, 200)
        self.assertEqual(await (await self.client.get(listing, headers=native)).json(), [])
        speakers.set_live(self.booth, "")
        saved = await (await self.client.get(listing)).json()
        self.assertTrue(saved[0]["finished"])
        self.assertFalse(saved[0]["locked"])
        doc["archived"] = True
        remember()
        self.assertEqual(await (await self.client.get(listing)).json(), [])
        with self.gateway.db:
            self.gateway.db.execute("UPDATE booths SET enabled=0 WHERE id=?", (self.booth,))
        self.assertEqual((await self.client.post(path+"/device", headers=native)).status,404)

    async def test_old_booth_links_card_on_first_show_and_file_by_source(self):
        self.gateway.origin = self.origin
        remote, speakers = self.gateway.remote, self.plan.speakers
        source = secrets.token_hex(32)
        code = remote.assign(self.booth, source)
        file_code = remote.assign(self.booth, hashlib.sha256(b"presentation:file-id").hexdigest())
        doc = {"id":"service", "name":"Sunday", "segments":[{"id":"talk", "items":[
            {"id":"notice", "libraryCategory":"PPT", "presentation":{"presentationId":"canva-test"}},
            {"id":"slides", "libraryCategory":"PPT", "presentation":{"presentationId":"file-id"}}]}]}
        with self.gateway.db:
            self.gateway.db.execute("INSERT OR REPLACE INTO plan_snapshots VALUES (?,?,?)",
                                    (self.booth,json.dumps({"rundowns":[doc]}),100))
        speakers.set_live(self.booth, "service")
        async def join(key):
            response = await self.client.post("/remote/speaker/"+key+"/device", headers={"Origin":self.origin})
            return await response.json()
        self.assertEqual((await join(code))["segments"], [])
        self.assertEqual((await join(file_code))["name"], "Sunday")
        await remote.agent(self.booth, dict(body="open "+source, digest=secrets.token_hex(32), card=["service","notice"]))
        event = await join(code)
        self.assertEqual(event["name"], "Sunday")
        self.assertNotIn("presentation", event)
        self.assertEqual(remote.rooms[self.booth].speaker, code)
        self.assertTrue(speakers.waiting(code)["locked"])
        speakers.set_live(self.booth, "")
        self.assertNotIn(self.booth, remote.rooms)
        self.assertFalse(speakers.waiting(code)["locked"])

    async def test_speaker_pairing_is_per_device_and_survives_code_expiry(self):
        route, code, path = await self.speaker()
        headers = {"Origin":self.origin}
        listing = "/remote/speaker/events"
        self.assertEqual(len(await (await self.client.get(listing)).json()), 1)
        self.assertEqual((await self.client.post(path+"/device",headers=headers)).status,200)
        self.assertEqual(len(await (await self.client.get(listing)).json()), 1)
        # Share the original server, but keep the guest cookie jars separate.
        async with ClientSession(self.origin,cookie_jar=CookieJar(unsafe=True)) as guest:
            self.assertEqual((await guest.get(path)).status,404)
            self.assertEqual((await guest.post(path+"/options",headers=headers,json={"minutes":20})).status,404)
            ws = await guest.ws_connect("/remote/step",headers=headers)
            await ws.send_str(code+" "+secrets.token_hex(16))
            await ws.receive(timeout=2)
            self.assertEqual(ws.close_code,1008)
            self.assertEqual((await guest.post(path+"/device",headers=headers)).status,200)
            self.assertEqual((await guest.delete(path+"/device",headers=headers)).status,200)
            self.assertEqual(await (await guest.get(listing)).json(),[])
            with self.gateway.db:
                self.gateway.db.execute("UPDATE speaker_codes SET expires=0 WHERE code=?",(code,))
            self.assertEqual((await guest.post(path+"/device",headers=headers)).status,404)
            self.assertEqual((await self.client.get(path)).status,200)
            self.assertEqual((await self.client.post(path+"/device",headers=headers)).status,200)
            self.assertEqual((await self.client.delete(route,headers=self.pic(**{"If-Match":code}))).status,200)
            self.assertEqual(await (await self.client.get(listing)).json(),[])
            # Reserved after revocation, never usable as a general presentation code.
            self.assertEqual((await guest.post(path+"/device", headers=headers)).status,404)
            ws = await guest.ws_connect("/remote/step",headers=headers)
            await ws.send_str(code+" "+secrets.token_hex(16))
            await ws.receive(timeout=2)
            self.assertEqual(ws.close_code,1008)

    async def test_remote_native_and_web_share_authority_but_not_device_credentials(self):
        route, code, path = await self.speaker()
        origin = {"Origin": self.origin}
        app = {**origin, "Authorization": "Bearer " + secrets.token_hex(32)}
        other = {**origin, "Authorization": "Bearer " + secrets.token_hex(32)}
        listing = "/remote/speaker/events"
        # Even if the HTTP client has a paired browser cookie, the native
        # device has to present its own valid invitation.
        self.assertEqual((await self.client.get(path, headers=app)).status, 404)
        self.assertEqual((await self.client.get(path, headers={"Authorization": "Bearer bad"})).status, 401)
        self.assertEqual((await self.client.post(path+"/device", headers={**app, "Origin":"https://other.test"})).status, 403)
        paired = await self.client.post(path+"/device", headers=app)
        self.assertEqual(paired.status, 200)
        self.assertNotIn("Set-Cookie", paired.headers)
        self.assertEqual(await paired.json(), (await (await self.client.get(listing)).json())[0])
        self.assertEqual((await self.client.get(path, headers=other)).status, 404)
        self.assertEqual((await self.client.post(path+"/options", headers=app, json={"minutes":25})).status, 200)
        self.assertEqual((await (await self.client.get(path)).json())["minutes"], 25)
        with self.gateway.db:
            self.gateway.db.execute("UPDATE speaker_codes SET expires=0 WHERE code=?", (code,))
        self.assertEqual((await self.client.post(path+"/device", headers=other)).status, 404)
        self.assertEqual((await self.client.post(path+"/device", headers=app)).status, 200)
        async with self.client.ws_connect("/remote/step", headers=app) as ws:
            await ws.send_str(code+" "+secrets.token_hex(16))
            self.assertFalse((await ws.receive_json(timeout=2))["locked"])
            self.plan.speakers.set_live(self.booth, "service")
            self.assertTrue((await ws.receive_json(timeout=2))["locked"])
            self.assertEqual((await self.client.post(path+"/options", headers=app, json={"minutes":12})).status, 409)
            self.assertEqual((await self.client.delete(path+"/device", headers=app)).status, 200)
            await ws.receive(timeout=2)
            self.assertEqual(ws.close_code, 1008)
        self.assertEqual(await (await self.client.get(listing, headers=app)).json(), [])
        self.assertEqual((await self.client.get(path)).status, 200)

    async def test_speakers_sharing_wifi_can_pair_without_consuming_the_failed_code_limit(self):
        _, code, path = await self.speaker()
        headers = {"Origin":self.origin}
        missing = "/remote/speaker/" + ("b123" if code == "a123" else "a123") + "/device"
        async with ClientSession(self.origin) as guest:
            for _ in range(9):
                self.assertEqual((await guest.post(path+"/device", headers=headers)).status,200)
            for _ in range(8):
                self.assertEqual((await guest.post(missing, headers=headers)).status,404)
            self.assertEqual((await guest.post(path+"/device", headers=headers)).status,429)
            self.assertEqual((await self.client.post(path+"/device", headers=headers)).status,200)

    async def test_speaker_schedule_does_not_leak_private_items_or_other_access(self):
        route, code, path = await self.speaker()
        doc = self.snapshot["rundowns"][0]
        doc.update(name="Seminar",date="2026-12-20",startMinute=420)
        doc["segments"] += [{"name":"Pengumuman","id":"news","items":[{"id":"a"},{"id":"b"}]},
            {"name":"Session two","items":[{"id":"second","libraryCategory":"PPT","operatorNote":"Private"}]},
            {"name":"Session three","items":[{"id":"third","libraryCategory":"PPT","planningTitle":"Private"}]}]
        def save():
            with self.gateway.db:
                self.gateway.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?",
                                        (json.dumps(self.snapshot),self.booth))
        save()
        for item in ("second","third"):
            response = await self.client.post(route.replace("notice",item),headers=self.pic())
            other = (await response.json())["code"]
            self.assertEqual((await self.client.get("/remote/speaker/"+other)).status,404)
        listing = "/remote/speaker/events"
        events = await (await self.client.get(listing)).json()
        self.assertEqual([e["code"] for e in events],[code])
        self.assertEqual([s["mine"] for s in events[0]["segments"]],[True,False,False,False])
        self.assertNotIn("Private",json.dumps(events))
        speakers = self.plan.speakers
        speakers.set_live(self.booth,"service")
        speakers.service(self.booth,dict(document="service",revision="0",run=1,second=100,
                                         segment="news",item="b",elapsed=2,skipped=[]))
        self.assertEqual(speakers.waiting(code)["progress"],{"kind":"card","number":2,"total":2})
        self.assertNotIn("before",speakers.waiting(code))
        speakers.set_live(self.booth,"")
        self.assertTrue((await (await self.client.get(listing)).json())[0]["finished"])
        doc.update(archived=True)
        save()
        self.assertEqual(await (await self.client.get(listing)).json(),[])

    async def test_standby_counts_mixed_cards_across_skips_and_backtracking(self):
        _, code, _ = await self.speaker()
        speakers = self.plan.speakers
        doc = self.snapshot["rundowns"][0]
        doc["segments"].insert(0, {"id":"intro", "name":"Opening", "items":[
            {"id":"music","libraryCategory":"Song","presentation":{"name":"Welcome"}},
            {"id":"omit","placeholder":"Skipped title"},
            {"id":"note","stageNote":"Private stage direction"},
            {"id":"film","media":{"name":"Film"},"operatorNote":"Private cue"},
            {"id":"talk","planningTitle":"  Greeting  ","presentation":{"name":"Private deck"}},
            {"id":"end","placeholder":"Prayer","liturgyText":"Private text"}]})
        with self.gateway.db:
            self.gateway.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?",
                                    (json.dumps(self.snapshot),self.booth))
        speakers.set_live(self.booth, doc["id"])
        # Joining a run already on card two cannot infer the first card's duration.
        speakers.service(self.booth, dict(document=doc["id"],revision="0",run=0,second=9,
                         segment="intro",item="film",elapsed=20,skipped=["omit"]))
        self.assertNotIn("_segment_start", speakers.waiting(code))
        starts = []
        for item, number, title in [("music",1,"Welcome"), ("film",2,"Film"), ("end",4,"Prayer"),
                                    ("talk",3,"Greeting")]:
            speakers.service(self.booth, dict(document=doc["id"],revision=str(doc.get("revision","0")),
                run=1,second=9,segment="intro",item=item,elapsed=2,skipped=["omit"]))
            state = speakers.waiting(code)
            starts.append(state["_segment_start"])
            self.assertEqual(state["progress"],dict(kind="card",title=title,number=number,total=4))
            self.assertNotIn("Private",json.dumps(state))
            self.assertNotIn("Skipped title",json.dumps(state))
            if item != "talk":
                self.assertNotIn("Greeting",json.dumps(state))
        self.assertEqual(len(set(starts)), 1)
        speakers.service(self.booth, dict(document=doc["id"],revision="0",run=1,second=10,
                         segment="talk",item="notice",elapsed=0,skipped=[]))
        self.assertGreater(speakers.waiting(code)["_segment_start"], starts[0])
        self.assertNotIn("_entry", speakers.service_status(self.booth))

    async def test_get_ready_only_on_last_two_playable_cards_before_this_invitation(self):
        s, db, code = self.plan.speakers, self.gateway.db, "j804"
        doc = {"id":"service","revision":"9","segments":[
            {"id":"songs","items":[{"id":str(i)} for i in range(1,6)] + [{"id":"note","stageNote":"Private"}]},
            {"id":"talk","items":[{"id":"notice"},{"id":"guest"}]}]}
        with db:
            db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?", (json.dumps({"rundowns":[doc]}),self.booth))
            db.execute("INSERT INTO plan_speakers(code,booth,document,item) VALUES (?,?,?,?)",(code,self.booth,"service","notice"))
        s.set_live(self.booth,"service")
        def ready(i, **override):
            s.service(self.booth,dict(document="service",revision="9",run=1,second=30,elapsed=0,
                                     segment="songs",item=str(i),skipped=[]) | override)
            return s.waiting(code).get("getReady")
        self.assertEqual([ready(i) for i in range(1,6)], [False,False,False,True,True])
        self.assertTrue(ready(3, skipped=["4"]))
        self.assertFalse(ready(4, skipped=["notice"]))
        self.assertFalse(ready(4, done=["notice"]))
        self.assertFalse(ready("notice", segment="talk"))
        self.assertIsNone(ready(4, revision="8"))

    async def test_ready_push_requires_native_pairing_and_follows_the_right_card_once(self):
        s, db, code = self.plan.speakers, self.gateway.db, "j804"
        doc = {"id":"service","revision":"9","segments":[
            {"id":"songs","items":[{"id":str(i)} for i in range(1,6)]},
            {"id":"talk","items":[{"id":"notice"},{"id":"guest"}]}]}
        headers = {"Origin":self.origin, "Authorization":"Bearer "+secrets.token_hex(32)}
        device = self.gateway.digest("speaker-app","",headers["Authorization"][7:])
        self.gateway.origin = self.origin
        path = "/remote/speaker/push"
        data = {"token":"ExponentPushToken["+secrets.token_hex(16)+"]","language":"id"}
        async def register(body):
            return (await self.client.post(path,headers=headers,json=body)).status
        self.assertEqual((await self.client.post(path,headers={"Origin":self.origin},json=data)).status,401)
        self.assertEqual(await register(data),403)
        with db:
            db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?", (json.dumps({"rundowns":[doc]}),self.booth))
            db.execute("INSERT INTO plan_speakers(code,booth,document,item) VALUES (?,?,?,?)",(code,self.booth,"service","notice"))
            db.execute("INSERT INTO speaker_devices VALUES (?,?)",(device,code))
        self.assertEqual(await register(data | {"token":"not-a-token"}),400)
        self.assertEqual(await register(data),200)
        s.set_live(self.booth,"service")
        def step(i, run=1):
            s.service(self.booth,dict(document="service",revision="9",run=run,second=30,elapsed=0,
                                       segment="songs",item=str(i),skipped=[]))
        with patch.object(s.push,"request",new=AsyncMock(return_value=[{"status":"ok"}])) as send:
            step(3)
            await asyncio.sleep(0)
            send.assert_not_called()
            step(4)
            await asyncio.sleep(0)
            step(5)
            await asyncio.sleep(0)
            send.assert_awaited_once()
            msg = send.await_args.args[1][0]
            self.assertEqual((msg["to"],msg["title"],msg["ttl"]),(data["token"],"Bersiaplah",30))
            self.assertNotIn(code,json.dumps(msg))
            self.assertEqual(await register(data | {"token":None}),200)
            step(4,2)
            await asyncio.sleep(0)
            self.assertEqual(send.await_count,1)
            self.assertEqual(await register(data | {"language":"en"}),200)
            send.return_value = [{"status":"error","details":{"error":"DeviceNotRegistered"}}]
            step(4,3)
            await asyncio.sleep(0)
            self.assertEqual(send.await_args.args[1][0]["title"],"Get ready")
            self.assertEqual(db.execute("SELECT count(*) FROM speaker_push").fetchone()[0],0)
            self.assertEqual(await register(data),200)
            await self.client.delete("/remote/speaker/"+code+"/device",headers=headers)
            self.assertEqual(db.execute("SELECT count(*) FROM speaker_push").fetchone()[0],0)

    async def test_standby_only_shares_current_progress_and_never_predicts_from_an_old_clock(self):
        speakers = self.plan.speakers
        db, code = self.gateway.db,"k509"
        doc = {"id":"service","revision":"9","segments":[
            {"id":"songs","name":"Pujian","items":[{"id":"song","operatorNote":"Private",
              "libraryCategory":"Song","presentation":{"name":"Public song"}},{"id":"another","libraryCategory":"Song",
              "presentation":{"name":"Private song"}},{"id":"private","stageNote":"Private"}]},
            {"id":"prayer","items":[{"id":"prayer"}]},
            {"id":"talk","items":[{"id":"notice"}]}]}
        with db:
            db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?",(json.dumps({"rundowns":[doc]}),self.booth))
            db.execute("INSERT INTO plan_speakers(code,booth,document,item) VALUES (?,?,?,?)",(code,self.booth,"service","notice"))
        speakers.set_live(self.booth,"service")
        visit = dict(document="service",revision="9",run=1,second=36000,segment="songs",item="song",elapsed=300,
                     skipped=[],estimate=15,stage=60,running=True)
        speakers.service(self.booth,visit)
        first = speakers.waiting(code)
        self.assertTrue(first["locked"])
        self.assertEqual(first["before"],1)
        self.assertEqual(first["current"],0)
        self.assertEqual(first["progress"],{"kind":"song","number":1,"total":2,"title":"Public song"})
        self.assertEqual([s["mine"] for s in first["segments"]], [False,False,True])
        self.assertNotIn("Private",json.dumps(first))
        self.assertNotIn("notice",json.dumps(first))
        speakers.service(self.booth,visit | {"skipped":["prayer"]})
        self.assertEqual(speakers.waiting(code)["after"],"Pujian")
        self.assertEqual(speakers.waiting(code)["before"],0)
        speakers.service(self.booth,visit | {"segment":"prayer","item":"prayer","videoRemaining":15})
        self.assertEqual(speakers.waiting(code)["progress"],{"kind":"card","number":1,"total":1})
        self.assertEqual(speakers.waiting(code)["remaining"],15)
        self.assertFalse(speakers.waiting(code)["segments"][0]["done"])
        speakers.service(self.booth,visit | {"segment":"prayer","item":"prayer","done":["song","another"]})
        self.assertTrue(speakers.waiting(code)["segments"][0]["done"])
        self.assertNotIn("done",speakers.service_status(self.booth))
        speakers.service(self.booth,visit | {"skipped":["notice"]})
        self.assertNotIn("before",speakers.waiting(code))
        stamp, sample = speakers.services[self.booth]
        speakers.services[self.booth] = (stamp-10, sample)
        self.assertEqual(speakers.waiting(code),{"locked":True,"stale":True})
        self.assertEqual(speakers.service_status(self.booth)["second"],36000)
        speakers.service(self.booth,visit | {"run":2,"revision":"10"})
        self.assertEqual(speakers.waiting(code),{"locked":True,"stale":True})
        self.assertEqual(speakers.service_status(self.booth)["run"],2)
        clip = {"root":"notice","playing":True,"item":"song","elapsed":9}
        speakers.video(self.booth, {"document":"service","video":clip})
        self.assertEqual(speakers.waiting(code)["video"]["timer"],[60,True])
        speakers.video(self.booth, {"document":"earlier","video":clip | {"elapsed":30}})
        self.assertEqual(speakers.waiting(code)["video"]["elapsed"],9)
        speakers.service(self.booth,{})
        self.assertEqual(speakers.waiting(code),{"locked":True,"stale":True})
        self.assertEqual(speakers.service_status(self.booth)["second"],36000)
        speakers.set_live(self.booth,"")
        self.assertEqual(speakers.service_status(self.booth),{})
        self.assertNotIn(self.booth,speakers.playback)
        self.assertFalse(speakers.waiting(code)["locked"])

    async def test_identical_reupload_reuses_checked_previews_after_the_first_file_is_removed(self):
        checks = self.plan.rehearsal
        def render(path, kind, digest, work, output, *args):
            (output / "1.jpg").write_bytes(b"preview")
            return {"pages":1, "steps":1, "clips":0, "warnings":[], "proofs":["A"], "keys":["K"]}
        with patch("rehearsal.inspect", side_effect=render) as inspect:
            first = (await self.upload(b"%PDF-1.7\n%%EOF", "Talk.pdf"))["version"]
            again = await self.upload(b"%PDF-1.7\n%%EOF", "Renamed.pdf")
            second = again["version"]
            async with asyncio.timeout(4):
                while checks.report(second)["state"] == "checking":
                    await asyncio.sleep(.01)
            self.assertEqual(inspect.call_count,1)
            self.assertTrue(checks.report(second)["reused"])
            checks.purge(first)
            self.assertEqual(checks.picture(second,1).read_bytes(),b"preview")
            saved = await self.upload(b"%PDF-1.7\n%%EOF", "Sunday.pdf", route=self.base+"/"+again["id"],
                                      method="PUT", status=200, **{"If-Match": '"'+second+'"'})
            self.assertTrue(checks.report(saved["version"])["reused"])
            self.assertIsNone(checks.picture(second,1))
            self.assertEqual(checks.picture(saved["version"],1).read_bytes(),b"preview")
            self.assertEqual(inspect.call_count,1)

    async def test_rehearsal_retries_once_and_rechecks_only_failed_versions(self):
        checks = self.plan.rehearsal
        pdf = b"%PDF-1.7\n%%EOF"
        ok = {"pages": 1, "clips": 0, "steps": 1, "warnings": []}
        route = self.base.split("/items/")[0] + "/rehearse?failed=1"

        async def finished(upload):
            async with asyncio.timeout(4):
                while (report := checks.report(upload["version"]))["state"] == "checking":
                    await asyncio.sleep(.01)
            return report

        outcomes = [TimeoutError(), ok.copy(), ValueError(), ValueError(),
                    subprocess.TimeoutExpired("render", 75), subprocess.TimeoutExpired("render", 75)]
        with patch("rehearsal.inspect", side_effect=outcomes) as inspect:
            recovered = await self.upload(pdf, "Recovered.pdf")
            self.assertEqual((await finished(recovered))["state"], "ok")
            broken = await self.upload(pdf, "Broken.pdf")
            self.assertFalse((await finished(broken))["interrupted"])
            paused = await self.upload(pdf, "Paused.pdf")
            self.assertTrue((await finished(paused))["interrupted"])
            self.assertEqual(inspect.call_count, 6)

        doc = {"id":"service", "segments":[{"items":[{"id":"notice"}]}]}
        report = checks.rundowns(self.booth, {"rundowns":[doc]}, [], self.plan.assets.shelf(self.booth), [])["service"]
        self.assertEqual(report["checked"], 1)
        self.assertEqual({i["version"]:i["kind"] for i in report["issues"]},
                         {broken["version"]:"file", paused["version"]:"interrupted"})
        with patch("rehearsal.inspect", side_effect=[ok.copy(), ok.copy()]) as inspect:
            async with self.client.post(route, headers=self.pic(), json={}) as response:
                self.assertEqual(response.status, 200, await response.text())
            self.assertEqual((await finished(broken))["state"], "ok")
            self.assertEqual((await finished(paused))["state"], "ok")
            self.assertEqual(inspect.call_count, 2)

    async def test_embedded_clip_repair_keeps_previews_without_counting_the_file_as_ready(self):
        doc = {"id": "service", "revision": "9", "segments": [{"items": [{"id": "talk"}]}]}
        files = [{"document": "service", "item": "talk", "version": "current", "name": "Sermon.pptx"}]
        report = dict(state="ok", pages=4, clips=2, steps=6, warnings=[], mediaIssue="Check slide 3.")
        with patch.object(self.plan.rehearsal, "report", return_value=report):
            def summary():
                return self.plan.rehearsal.rundowns(self.booth, {"rundowns": [doc]}, [], files, [])["service"]
            result = summary()
            self.assertEqual((result["checked"], result["total"], result["pages"]), (0, 1, 4))
            issue, = result["issues"]
            self.assertEqual((issue["kind"], issue["version"], issue["message"]), ("embedded", "current", "Check slide 3."))
            report.pop("mediaIssue")
            self.assertEqual(summary()["checked"], 1)
            self.assertEqual(summary()["issues"], [])

    async def test_rehearsal_separates_booth_checks_from_server_progress(self):
        card = {"id": "talk", "presentation": {"presentationId": "deleted"}}
        doc = {"id": "service", "revision": "8", "segments": [{"items": [card]}]}
        reports = {
            "local": {"state": "booth"},
            "failed": {"state": "error", "message": "Unreadable file"},
            "working": {"state": "checking"},
            "ready": {"state": "ok", "pages": 3, "steps": 3, "clips": 0, "warnings": ["Review fonts"]},
        }
        files = [{"document": "service", "item": "talk", "version": key, "name": key + ".pptx"}
                 for key in reports]
        with patch.object(self.plan.rehearsal, "report", reports.__getitem__):
            result = self.plan.rehearsal.rundowns(self.booth, {"rundowns": [doc]}, [], files + files[:1], [])
        report = result["service"]
        self.assertEqual(report["total"] - report["boothOnly"], 3)
        self.assertEqual(report["checked"], 1)
        self.assertEqual(report["waiting"], 1)
        self.assertEqual([(i["kind"], i.get("file")) for i in report["issues"]],
                         [("reference", None), ("file", "failed.pptx"), ("note", "ready.pptx")])

    async def test_home_follows_live_for_browser_and_native_without_opening_a_card(self):
        _, code, path = await self.speaker()
        api = "/remote/speaker/events"
        native = {"Origin":self.origin, "Authorization":"Bearer "+secrets.token_hex(32)}
        self.assertEqual((await self.client.post(path+"/device", headers=native)).status, 200)
        speakers = self.plan.speakers
        response = await self.client.get(api)
        upcoming = response.headers["ETag"]
        event, = await response.json()
        self.assertFalse(event["locked"] or event["finished"])
        async def watch(tag, headers):
            return await self.client.get(api, headers={**headers, "If-None-Match":tag})
        async def change(tag, live):
            polls = [asyncio.create_task(watch(tag, h)) for h in ({}, native)]
            for _ in range(80):
                if len(speakers.home_watchers.get(self.booth, ())) == 2:
                    break
                await asyncio.sleep(.01)
            self.assertEqual(len(speakers.home_watchers[self.booth]), 2)
            speakers.set_live(self.other, "unrelated")
            self.assertFalse(any(w.is_set() for w in speakers.home_watchers[self.booth]))
            speakers.set_live(self.booth, "service" if live else "")
            results = await asyncio.wait_for(asyncio.gather(*polls), 2)
            self.assertFalse(speakers.home_watchers)
            for response in results:
                self.assertEqual(response.status, 200)
                card, = await response.json()
                self.assertEqual((card["code"],card["locked"],card["finished"]), (code,live,not live))
            return results[0].headers["ETag"]
        active = await change(upcoming, True)
        finished = await change(active, False)
        speakers.HOME_WAIT = .04
        self.assertEqual((await watch(finished, {})).status, 304)
        self.assertFalse(speakers.home_watchers)
        # A stale tag catches changes that happened between requests. A different
        # device cannot use a known tag to watch or fetch this event.
        self.assertEqual((await watch(active, {})).status, 200)
        unknown = {"Authorization":"Bearer "+secrets.token_hex(32)}
        self.assertEqual(await (await watch(finished, unknown)).json(), [])
        self.assertEqual((await self.client.delete(path+"/device", headers=native)).status, 200)
        self.assertEqual(await (await watch(finished, native)).json(), [])

    async def test_standby_pulse_requires_fresh_booth_progress(self):
        _, code, _ = await self.speaker()
        speakers = self.plan.speakers
        speakers.set_live(self.booth, "service")
        sample = dict(document="service", revision="0", run=1, segment="talk",
                      item="notice", second=1234, elapsed=4, skipped=[])
        speakers.service(self.booth, sample)
        async with self.client.ws_connect("/remote/step?pulse=1", headers={"Origin":self.origin}) as phone:
            await phone.send_str(code+" "+secrets.token_hex(16))
            self.assertEqual(await phone.receive_json(timeout=2), {"pulse":True})
            first = await phone.receive_json(timeout=2)
            self.assertEqual(first["progress"]["number"], 1)
            self.assertEqual(first.pop("segmentElapsed"), 4)
            self.assertNotIn("_segment_start", first)
            self.assertEqual(await phone.receive_json(timeout=4), {"pulse":True})
            speakers.service(self.booth, {})
            self.assertTrue((await phone.receive_json(timeout=4))["stale"])
            speakers.service(self.booth, sample)
            resumed = await phone.receive_json(timeout=4)
            self.assertGreaterEqual(resumed.pop("segmentElapsed"), 8)
            self.assertEqual(resumed, first)

    async def test_offline_booth_reopens_uploads_for_the_waiting_phone(self):
        _, code, path = await self.speaker()
        self.plan.speakers.RECONNECT_GRACE = .2
        auth = {"Authorization":"Bearer "+self.agent}
        profile = dict(name="Booth", passcode="05315320", enabled=True, liveRundown="service")
        headers = {"Origin":self.origin, "X-File-Name":"sermon.jpg"}
        agent = await self.client.ws_connect("/agent/control/"+self.booth, headers=auth)
        await agent.send_json(profile)
        await agent.receive_json(timeout=2)
        phone = await self.client.ws_connect("/remote/step", headers={"Origin":self.origin})
        await phone.send_str(code+" "+secrets.token_hex(16))
        self.assertEqual(await phone.receive_json(timeout=2), {"standby":True, "locked":True, "stale":True})
        # Missing slide telemetry alone must never unlock the event.
        await asyncio.sleep(.25)
        self.assertTrue((await (await self.client.get(path)).json())["locked"])
        await agent.close()
        self.assertEqual((await self.client.post(path+"/file", headers=headers)).status, 409)
        self.assertEqual(await phone.receive_json(timeout=2), {"standby":True, "locked":False})
        saved, = await (await self.client.get("/remote/speaker/events")).json()
        self.assertFalse(saved["finished"])
        self.assertFalse(saved["locked"])
        jpg = (Path(__file__).parent.parent/"ui/test/fixtures/media-poster.jpg").read_bytes()
        self.assertEqual((await self.client.post(path+"/file",headers=headers,data=jpg)).status, 201)
        self.assertFalse((await (await self.client.get(path)).json())["files"][0]["arrived"])
        async with self.client.ws_connect("/agent/control/"+self.booth, headers=auth) as agent:
            await agent.send_json(profile)
            self.assertTrue((await phone.receive_json(timeout=2))["locked"])
            self.assertEqual((await self.client.post(path+"/file",headers=headers,data=jpg)).status, 409)
        await phone.close()

    async def test_restart_releases_only_booths_that_do_not_reconnect(self):
        for booth in (self.booth, self.other):
            self.plan.speakers.set_live(booth, "service")
        await self.client.close()
        self.gateway.db.close()
        with patch("speakers.Speakers.RECONNECT_GRACE", .3):
            await self.start()
        speakers = self.plan.speakers
        self.assertEqual(speakers.live(self.other), "service")
        auth = {"Authorization":"Bearer "+self.agent}
        async with self.client.ws_connect("/agent/control/"+self.booth, headers=auth) as agent:
            await agent.send_json(dict(name="Booth", passcode="05315320", enabled=True, liveRundown="service"))
            await agent.receive_json(timeout=2)
            self.assertNotIn(self.booth, speakers.release_timers)
            await asyncio.sleep(.4)
            self.assertEqual(speakers.live(self.booth), "service")
            self.assertEqual(speakers.live(self.other), "")

    @unittest.skipUnless(shutil.which("ffmpeg"), "FFmpeg is required for server previews")
    async def test_booth_invitation_skips_reconnect_grace_on_explicit_exit(self):
        route, code, path = await self.speaker()
        remote = self.gateway.remote
        source = secrets.token_hex(32)
        with self.gateway.db:
            self.gateway.db.execute("UPDATE canva_remotes SET source=? WHERE code=?", (source,code))
        remote.bind(self.booth, code, "canva-test")
        self.assertIsNone(remote.presentation_code(code))
        headers = {"Origin":self.origin,"X-File-Name":"sermon.jpg"}
        native = {**headers, "Authorization":"Bearer "+secrets.token_hex(32)}
        joined = await (await self.client.post(path+"/device",headers=native)).json()
        self.assertNotIn("presentation",joined)
        self.assertEqual((await self.client.get(path,headers=native)).status,200)
        for reason in (b"", b"booth shutdown"):
            agent = await self.client.ws_connect("/agent/control/"+self.booth,
                                                headers={"Authorization":"Bearer "+self.agent})
            await agent.send_json(dict(name="Booth",passcode="05315320",enabled=True,liveRundown="service"))
            self.assertEqual((await agent.receive_json(timeout=3))["speakerLinks"], [["service","notice",code]])
            await remote.agent(self.booth, dict(body="open "+source, digest=secrets.token_hex(32),
                                                card=["service","other-card"]))
            self.assertNotIn(self.booth,remote.rooms)
            await agent.close(code=1000,message=reason)
            for _ in range(40):
                if self.booth not in self.gateway.controls:
                    break
                await asyncio.sleep(.025)
            self.assertNotIn(self.booth,self.gateway.controls)
            self.assertEqual(bool(self.plan.speakers.live(self.booth)),not reason)
            if not reason:
                self.assertEqual((await self.client.post(path+"/file",headers=headers)).status,409)
        jpg = (Path(__file__).parent.parent/"ui/test/fixtures/media-poster.jpg").read_bytes()
        self.assertEqual((await self.client.post(path+"/file",headers=native,data=jpg)).status,201)
        status = await (await self.client.get(path)).json()
        self.assertFalse(status["files"][0]["arrived"])
        self.assertEqual((await self.client.delete(route,headers=self.pic(**{"If-Match":code}))).status,200)
        self.assertEqual((await self.client.post(path+"/device",headers=native)).status,404)
        self.assertFalse(remote.lookup(self.booth,source))

    async def test_speaker_offline_rehearsal_and_inflight_upload_lock(self):
        _, code, path = await self.speaker()
        jpg = (Path(__file__).parent.parent / "ui/test/fixtures/media-poster.jpg").read_bytes()
        headers = {"Origin":self.origin,"X-File-Name":"sermon.jpg"}
        async with self.client.post(path+"/file",data=jpg,headers=headers) as upload:
            self.assertEqual(upload.status,201,await upload.text())
        for _ in range(150):
            item = (await (await self.client.get(path)).json())["files"][0]
            if item["check"]["state"] != "checking":
                break
            await asyncio.sleep(.04)
        self.assertEqual(item["check"]["state"],"ok")
        self.assertEqual(item["check"]["pages"],1)
        self.assertFalse(item["arrived"])
        image = await self.client.get(path+"/"+item["version"]+"/1")
        self.assertTrue((await image.read()).startswith(b"\xff\xd8\xff"))
        report = self.plan.rehearsal.rundowns(self.booth,self.snapshot,[],self.plan.assets.shelf(self.booth),[])
        self.assertEqual(report["service"]["checked"],1)
        async def start_during_scan(*_):
            self.plan.speakers.set_live(self.booth,"service")
        with patch.object(self.plan.assets,"verify_content",start_during_scan):
            async with self.client.post(path+"/file",data=jpg,headers=headers) as pending:
                self.assertEqual(pending.status,409,await pending.text())
        self.assertEqual(len(self.plan.speakers.files(code)),1)

    async def test_faith_reuses_connections_without_forwarding_credentials_to_another_pic(self):
        connections = set()

        async def identity(request):
            connections.add(request.transport)
            response = web.json_response([request.headers.get("Authorization"), request.headers.get("Cookie")])
            response.set_cookie("session", "first")
            return response

        app = web.Application()
        app.router.add_get("/identity", identity)
        async with TestServer(app) as server:
            self.plan.faithflow = str(server.make_url("/").with_host("localhost")).rstrip("/")
            self.assertEqual(await self.plan.faith("GET", "/identity", token="first"), ["first", None])
            self.assertEqual(await self.plan.faith("GET", "/identity"), [None, None])
            self.assertEqual(len(connections), 1)

    async def test_drive_checks_access_and_version_and_sends_the_same_bytes_to_both_clients(self):
        ident = "presentation_12345"
        link = f"https://drive.google.com/file/d/{ident}/view?resourcekey=0-example"
        body = {"link": link}
        preview = f"/plan/api/booths/{self.booth}/drive"
        deck = f"/agent/drive/{self.booth}"
        agent = {"Authorization": "Bearer " + self.agent}
        pdf = b"%PDF-1.7\n" + b"a" * 1024 + b"\n%%EOF"
        meta = {"id": ident, "name": "Khotbah minggu.pdf", "version": "42", "size": str(len(pdf)),
                "mimeType": "application/pdf", "capabilities": {"canDownload": True}}
        data = pdf
        change = False
        connections = set()

        async def google(request):
            connections.add(request.transport)
            self.assertEqual(request.headers.get("X-Goog-Api-Key"), "server-only")
            self.assertNotIn("key", request.query)
            self.assertEqual(request.headers.get("X-Goog-Drive-Resource-Keys"), ident + "/0-example")
            if request.path.endswith("/export"):
                self.assertEqual(request.query.get("mimeType"), "application/pdf")
                return web.Response(body=pdf)
            if request.query.get("alt") == "media":
                if change:
                    meta["version"] = "43"
                return web.Response(body=data)
            return web.json_response(meta)

        app = web.Application()
        app.router.add_get("/" + ident, google)
        app.router.add_get("/" + ident + "/export", google)
        server = TestServer(app)
        await server.start_server()
        self.addAsyncCleanup(server.close)
        self.enterContext(patch("plan_drive.API", str(server.make_url("/"))))

        async def post(route, status, payload=None, headers=None, method="POST"):
            result = await self.client.request(method, route, json=payload or body,
                                               headers=self.pic() if headers is None else headers)
            self.assertEqual(result.status, status, await result.read())
            return result

        self.plan.assets.drive.key = ""
        await post(preview, 503)
        self.plan.assets.drive.key = "server-only"
        await post(deck, 404, headers={})
        await post(preview, 400, {"link": link.replace(".com/", ".com.example.org/")})
        await post(preview, 400, {"link": link.replace("/file/d/", "/drive/folders/")})
        meta["capabilities"]["canDownload"] = False
        await post(preview, 403)
        meta["capabilities"]["canDownload"] = True
        info = await (await post(preview, 200)).json()
        self.assertEqual(len(connections), 1)
        self.assertEqual(info, {"name": meta["name"], "export": False, "bytes": len(pdf), "version": "42"})
        endpoint = self.base + "/drive"
        await post(endpoint, 409, body | {"version": "41"})
        body["version"] = "42"
        data = b"x" * len(pdf)
        await post(endpoint, 415)
        data = pdf
        file = await (await post(endpoint, 201)).json()
        self.assertEqual(file["digest"], hashlib.sha256(pdf).hexdigest())
        self.assertNotIn("link", file)
        self.assertEqual((await (await post(endpoint, 200)).json())["id"], file["id"])
        response = await post(deck, 200, headers=agent)
        self.assertEqual(response.headers["X-Media-SHA256"], file["digest"])
        self.assertEqual(response.headers["X-Media-Name"], quote(meta["name"]))
        self.assertEqual(await response.read(), pdf)
        change = True
        revision = self.base + "/" + file["id"] + "/drive"
        match = self.pic(**{"If-Match": '"' + file["version"] + '"'})
        await post(revision, 409, headers=match, method="PUT")
        self.assertEqual(self.plan.assets.shelf(self.booth)[0]["version"], file["version"])
        body["link"] = f"https://docs.google.com/presentation/d/{ident}/edit?resourcekey=0-example"
        body["version"] = "43"
        meta.update(name="Khotbah", mimeType="application/vnd.google-apps.presentation")
        self.assertTrue((await (await post(preview, 200)).json())["export"])
        self.assertEqual(await (await post(deck, 200, headers=agent)).read(), pdf)
        await post(deck, 415, body | {"kind": "video"}, headers=agent)
        change = False
        for kind, mime, ext, data in [("image", "image/png", "png", b"\x89PNG\r\n\x1a\n" + bytes(16)),
                                       ("video", "video/mp4", "mp4", b"\x00\x00\x00\x10ftyp" + bytes(16))]:
            meta.update(name="Khotbah." + ext, mimeType=mime, size=str(len(data)))
            await post(deck, 415, headers=agent)
            self.assertEqual(await (await post(deck, 200, body | {"kind": kind}, agent)).read(), data)
        self.assertFalse(list(self.plan.assets.root.glob("*.part")))

    async def test_receipt_does_not_select_a_poster_or_guess_by_name(self):
        item = {"id":"notice", "libraryCategory":"Media", "placeholder":"Pengumuman"}
        snapshot = {"rundowns":[{"id":"service", "revision":"2", "segments":[{"items":[item]}]}]}
        with self.gateway.db:
            self.gateway.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?",
                                    (json.dumps(snapshot), self.booth))
        files = [await self.upload(b"\x89PNG\r\n\x1a\n" + bytes([i]), "Poster.png") for i in (1,2)]
        with self.gateway.db:
            self.gateway.db.executemany("INSERT INTO plan_asset_receipts VALUES (?,?,1)",
                                        [(f["id"], f["version"]) for f in files])
        self.gateway.plan_features[self.booth] = {"planMaterials"}
        self.plan.paired = lambda *_: {"online": True}
        path = "private/Poster 2.png"
        self.gateway.plan_call = AsyncMock(return_value=({"done":{"id":path}}, "e"))

        async def exchange(booth, client, action=None, **kw):
            if action is None:
                return json.loads(json.dumps(snapshot)), "e"
            current = action(snapshot)["editRundown"]["replace"]["segments"][0]["items"][0]
            item.clear()
            item.update(current)
            return {"done":{"revision":"3"}}, "e"

        self.gateway.plan_exchange = exchange
        def selected():
            shelf = self.plan.assets.shelf(self.booth)
            self.plan.assets.mark_usage(self.booth, shelf, snapshot, [])
            self.assertNotIn(path, json.dumps(shelf))
            return [f["version"] for f in shelf if f.get("usedBy") == "notice"]

        self.assertEqual(selected(), [])
        payload = {"kind":"editRundown", "epoch":"e", "doc":"service", "item":"notice", "revision":"2",
                   "action":"attach", "files":[{k: files[1][k] for k in ("id", "version")}]}
        url = f"/plan/api/booths/{self.booth}/materials"
        async with self.client.post(url, json=payload, headers=self.pic()) as response:
            self.assertEqual(response.status, 200, await response.text())
        self.assertEqual(selected(), [files[1]["version"]])
        item["media"]["path"] = "other/Poster 2.png"
        self.assertEqual(selected(), [])
        item["media"]["path"] = path
        with self.gateway.db:
            self.gateway.db.execute("UPDATE plan_assets SET blob=? WHERE id=?", ("f"*32, files[1]["id"]))
        self.assertEqual(selected(), [])
        self.assertEqual(self.gateway.db.execute("SELECT COUNT(*) FROM plan_media_sources").fetchone()[0], 0)

    def offline_source(self, category="PPT"):
        self.gateway.plan_features[self.booth] = {"planMaterials"}
        card = {"id": "notice", "libraryCategory": category, "placeholder": "Message"}
        doc = {"id": "service", "revision": "2", "segments": [{"id": "s", "items": [card]}]}
        self.plan.library.remember(self.booth, {"rundowns": [doc]}, "before")
        payload = {"action": "queue", "kind": "editRundown", "epoch": "before",
                   "doc": "service", "item": "notice", "revision": "2"}
        return payload, doc

    async def choose_file(self, data, status=200):
        async with self.client.post(f"/plan/api/booths/{self.booth}/materials",
                                    headers=self.pic(), json=data) as r:
            self.assertEqual(r.status, status, await r.text())
        return self.plan.placements.list(self.booth, "gkbj:pic")

    async def test_structure_before_file_and_only_exact_progress_until_placement(self):
        data, _ = self.offline_source()
        file = await self.upload(b"%PDF-1.6\n", "Talk.pdf")
        ref = {"id": file["id"], "version": file["version"]}
        choice, = await self.choose_file(data | {"files": [ref]})
        sync, db, booth = self.plan.file_sync, self.gateway.db, self.booth
        self.gateway.plan_features[booth].add("planSync")
        control = SimpleNamespace(send_json=AsyncMock(), closed=False)
        with patch.dict(self.gateway.controls, {booth: control}):
            with db:
                db.execute("""INSERT INTO plan_pending(booth,document,kind,account,base,edit,updated)
                    VALUES(?, 'service', 'editRundown', 'gkbj:pic', '', '{}', 0)""", (booth,))
            await self.plan.assets.kick(booth, control)
            control.send_json.assert_awaited_once_with({"event": "plan_sync", "files": sync.queue(booth)})
            row, = sync.queue(booth)
            self.assertEqual((row["itemId"], row["name"], row["selected"]), ("notice", "Talk.pdf", True))
            self.assertIn(booth, sync.deferred)
            with db:
                db.execute("DELETE FROM plan_pending WHERE booth=?", (booth,))
            await self.plan.assets.kick(booth, control)
            self.assertEqual(control.send_json.await_args.args[0]["event"], "plan_file")
            self.assertNotIn(booth, sync.deferred)
            sync.progress(booth, [ref | {"version": "wrong", "transferred": 4}, ref | {"transferred": 100}])
            self.assertEqual(sync.activity[booth], {})
            sync.progress(booth, [ref | {"transferred": 4, "path": "private"}])
            self.assertEqual(sync.activity[booth], {"download": ref | {"transferred": 4}})
            with db:
                db.execute("INSERT INTO plan_asset_receipts(id,version,confirmed) VALUES(?,?,1)",
                           (ref["id"], ref["version"]))
            self.assertTrue(sync.queue(booth)[0]["received"])
            sync.reset(booth)
            self.assertNotIn(booth, sync.activity)
        await self.choose_file(data | {"action": "cancel", "token": choice["token"]})
        self.assertEqual(sync.queue(booth), [])

    async def test_queued_file_is_pinned_and_survives_restart_but_not_replacement(self):
        data, _ = self.offline_source()
        file = await self.upload(b"%PDF-1.6\n", "Talk.pdf")
        ref = {"id": file["id"], "version": file["version"]}
        await self.choose_file(data | {"files": [ref, ref]}, 422)
        await self.choose_file(data | {"files": [ref | {"version": "0"*32}]}, 422)
        data["files"] = [ref]
        choice, = await self.choose_file(data)
        self.assertEqual(await self.choose_file(data), [choice])
        self.plan.placements.dispatch({self.booth})
        self.assertFalse(self.plan.placements.jobs)
        await self.client.close()
        self.gateway.db.close()
        await self.start()
        self.assertEqual(await self.choose_file(data), [choice])
        await self.choose_file(data | {"action": "cancel", "token": "stale"}, 409)
        new = await self.upload(b"%PDF-1.7\n", "Talk.pdf", method="PUT", status=200,
                                route=self.base+"/"+file["id"], **{"If-Match": '"'+file["version"]+'"'})
        self.assertEqual(self.plan.placements.list(self.booth, "gkbj:pic")[0]["issue"], "changed")
        replacement, = await self.choose_file(data | {"files": [ref | {"version": new["version"]}],
                                                     "token": choice["token"]})
        self.assertNotEqual(choice["token"], replacement["token"])
        with self.plan.db:
            self.plan.db.execute("DELETE FROM plan_access WHERE member='pic'")
        self.assertEqual(self.plan.placements.list(self.booth, "gkbj:pic"), [])

    async def test_cancel_or_live_mid_import_prevents_write_and_operator_keeps_the_card(self):
        data, doc = self.offline_source()
        file = await self.upload(b"%PDF-1.6\n", "Talk.pdf")
        data["files"] = [{"id": file["id"], "version": file["version"]}]
        with self.plan.db:
            self.plan.db.execute("INSERT INTO plan_asset_receipts VALUES (?,?,1)", (file["id"], file["version"]))
        async def exchange(booth, client, action=None, **kwargs):
            snap = {"rundowns": [json.loads(json.dumps(doc))]}
            if action:
                action(snap)
                self.fail("The edit must not be sent")
            return snap, "after"
        self.gateway.plan_exchange = exchange
        async def during(*_, **kwargs):
            if cancel:
                await self.choose_file(data | {"action": "cancel", "token": choice["token"]})
            else:
                self.plan.speakers.set_live(self.booth, "service")
            return {"deckImported": {"presentationId": "pdf-id"}}, "after"
        self.gateway.plan_call = AsyncMock(side_effect=during)
        for cancel in (True, False):
            choice, = await self.choose_file(data)
            self.plan.placements.dispatch({self.booth})
            await self.plan.placements.jobs[self.booth]
            self.assertEqual(self.plan.placements.list(self.booth, "gkbj:pic"), [] if cancel else [choice])
        self.assertEqual(self.gateway.plan_call.await_count, 2)
        self.plan.speakers.set_live(self.booth, "")
        card = doc["segments"][0]["items"][0]
        del card["placeholder"]
        card["presentation"] = {"presentationId": "operator"}
        self.plan.placements.dispatch({self.booth})
        await self.plan.placements.jobs[self.booth]
        self.assertEqual(self.plan.placements.list(self.booth, "gkbj:pic")[0]["issue"], "changed")
        self.assertEqual(self.gateway.plan_call.await_count, 2)

    async def test_saved_media_selection_uses_only_an_opaque_key_and_revalidates_the_shelf(self):
        data, doc = self.offline_source("Media")
        media = {"mediaShelf": {"assets": [
            {"name": "Video", "path": "private/one.mp4", "video": True},
            {"name": "Background", "path": "private/background.png", "background": True},
            {"name": "Missing", "path": "private/missing.png", "missing": True}]}}
        self.plan.library.remember_media(self.booth, media)
        asset, = self.plan.library.media(self.booth)
        self.assertNotIn("private", json.dumps(asset))
        await self.choose_file(data | {"key": "private/one.mp4"}, 422)
        await self.choose_file(data | {"key": asset["key"]})
        async def exchange(booth, client, action=None, **kwargs):
            if action == {"listMedia": {}}:
                return {"mediaShelf": {"assets": []}}, "new"
            self.assertIsNone(action)
            return {"rundowns": [doc]}, "new"
        self.gateway.plan_exchange = exchange
        self.plan.placements.dispatch({self.booth})
        await self.plan.placements.jobs[self.booth]
        self.assertEqual(self.plan.placements.list(self.booth, "gkbj:pic")[0]["issue"], "import")

    async def test_original_reuses_the_same_verified_booth_attachment_without_a_second_transfer(self):
        self.offline_source()
        body = b"%PDF-1.7\n"
        file = await self.upload(body, "Talk.pdf")
        free = self.plan.assets.available_bytes(self.booth)
        url = f"/agent/plan-files/{self.booth}/library"
        info = {"source": "deck-" + "a"*16, "name": "Talk.pdf", "revision": "3", "bytes": len(body),
                "digest": hashlib.sha256(body).hexdigest()}
        self.gateway.controls[self.booth] = AsyncMock(closed=False)
        self.plan.library.request = lambda booth: None
        try:
            async with self.client.post(url, headers={"Authorization": "Bearer " + self.agent},
                                        json={"files": [info]}) as response:
                self.assertEqual(await response.json(), {"wanted": []})
            version = self.plan.db.execute("SELECT blob FROM plan_originals").fetchone()[0]
            self.assertNotEqual(version, file["version"])
            self.assertEqual(self.plan.assets.available_bytes(self.booth), free)
            self.gateway.controls.pop(self.booth)  # PIC deletes the attachment after the booth closes.
            async with self.client.delete(self.base + "/" + file["id"],
                                          headers=self.pic() | {"If-Match": '"'+file["version"]+'"'}) as r:
                self.assertEqual(r.status, 204)
            self.assertEqual((self.plan.assets.root / version).read_bytes(), body)
            self.assertEqual(self.plan.assets.available_bytes(self.booth), free)
        finally:
            self.gateway.controls.pop(self.booth, None)

    async def test_library_original_requires_verified_content_and_active_membership(self):
        self.offline_source()
        url = f"/agent/plan-files/{self.booth}/library"
        headers = {"Authorization": "Bearer " + self.agent}
        body = b"%PDF-1.7\n"
        source = "deck-" + "a"*16
        info = {"source": source, "name": "Talk.pdf", "revision": "3", "bytes": len(body),
                "digest": hashlib.sha256(body).hexdigest()}
        self.plan.library.remember(self.booth, {"presentations": [
            {"id": source, "library": "PPT", "revision": "3", "name": "Talk"}]}, "new")
        self.gateway.controls[self.booth] = AsyncMock(closed=False)
        self.plan.library.request = lambda booth: None
        try:
            self.assertEqual((await self.client.post(url, json={"files": [info]})).status, 403)
            async with self.client.post(url, headers=headers, json={"files": [info]}) as r:
                self.assertEqual(await r.json(), {"wanted": [source]})
            upload = url+"/"+source
            auth = headers | {"X-Content-SHA256": info["digest"]}
            self.assertEqual((await self.client.put(upload, data=b"%PDF-1.6\n", headers=auth)).status, 422)
            self.plan.speakers.set_live(self.booth, "service")
            self.assertEqual((await self.client.put(upload, data=body, headers=auth)).status, 503)
            self.plan.speakers.set_live(self.booth, "")
            self.assertEqual((await self.client.put(upload, data=body, headers=auth)).status, 201)
            async with self.client.post(url, headers=headers, json={"files": [info]}) as r:
                self.assertEqual(await r.json(), {"wanted": []})
        finally:
            self.gateway.controls.pop(self.booth)
        version = self.plan.db.execute("SELECT blob FROM plan_originals").fetchone()[0]
        path = f"/plan/api/booths/{self.booth}/originals/{version}"
        async with self.client.get(path, headers=self.pic()) as r:
            self.assertEqual(await r.read(), body)
        self.assertEqual((await self.client.get(path.replace(self.booth, self.other), headers=self.pic())).status, 404)
        self.plan.library.remember(self.booth, {}, "after")
        self.assertEqual((await self.client.get(path, headers=self.pic())).status, 404)

    async def test_presentation_images_use_only_the_received_versions_on_the_saved_card(self):
        def category(value):
            snapshot = {"rundowns": [{"id": "service", "revision": "2", "segments": [{"id": "talk",
                        "items": [{"id": "notice", "libraryCategory": value, "placeholder": "Message"}]}]}]}
            self.gateway.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?", (json.dumps(snapshot), self.booth))
            return snapshot

        category("Media")
        await self.upload(b"%PDF-1.7\n", "Talk.pdf", status=415)
        snapshot = category("PPT")
        self.gateway.plan_features[self.booth] = {"planMaterials"}
        files = []
        for index in range(15):
            row = await self.upload(b"\x89PNG\r\n\x1a\n" + bytes([index]), f"{index+1}.png")
            files.append({k: row[k] for k in ("id", "version")})
        await self.upload(b"%PDF-1.7\n", "Talk.pdf", status=422)
        await self.upload(b"\x00\x00\x00\x10ftyp" + bytes(8), "Testimony.mp4")
        self.plan.paired = lambda *_: {"online": True}
        # Use the hash the booth derives from the ordered, exact revisions.
        files.reverse()
        deck = deck_id([dict(f, mime="image/png", blob=f["version"]) for f in files])
        self.gateway.plan_call = AsyncMock(return_value=({"deckImported": {"presentationId": deck}}, "e"))

        async def exchange(booth, client, action=None, **kwargs):
            self.assertEqual(kwargs["expected_epoch"], "e")
            if action is None:
                return json.loads(json.dumps(snapshot)), "e"
            card = action(snapshot)["editRundown"]["replace"]["segments"][0]["items"][0]
            self.assertEqual(card["presentation"]["presentationId"], deck)
            self.assertNotIn("placeholder", card)
            return {"done": {"revision": "3"}}, "e"

        self.gateway.plan_exchange = exchange
        url = f"/plan/api/booths/{self.booth}/materials"
        payload = {"action": "attach", "files": files, "kind": "editRundown", "epoch": "e",
                   "doc": "service", "revision": "2", "item": "notice"}
        for file in files[:-1]:
            self.gateway.db.execute("INSERT INTO plan_asset_receipts VALUES (?,?,1)", (file["id"], file["version"]))
        async with self.client.post(url, json=payload, headers=self.pic()) as response:
            self.assertEqual(response.status, 422, await response.text())
        self.gateway.plan_call.assert_not_awaited()
        self.gateway.db.execute("INSERT INTO plan_asset_receipts VALUES (?,?,1)", (files[-1]["id"], files[-1]["version"]))
        async with self.client.post(url, json=payload, headers=self.pic()) as response:
            self.assertEqual(response.status, 200, await response.text())
            saved = (await response.json())["document"]
            self.assertEqual(saved["revision"], "3")
        shelf = self.plan.assets.shelf(self.booth)
        self.plan.assets.mark_usage(self.booth, shelf, {"rundowns": [saved]}, [])
        self.assertEqual({f["version"] for f in shelf if f.get("usedBy") == "notice"},
                         {f["version"] for f in files})
        shelf = self.plan.assets.shelf(self.booth)
        self.plan.assets.mark_usage(self.booth, shelf, {"rundowns": [saved]},
                                    [{"id": "service", "draft": snapshot["rundowns"][0]}])
        self.assertFalse(any(f.get("usedBy") for f in shelf))
        self.assertEqual(self.gateway.plan_call.await_args.args[2], {"importPlanAttachment": {
            "imageSlides": files, "imageTitle": "Message", "card": {"documentId": "service", "itemId": "notice"}}})
        files[0]["version"] = "0" * 32
        async with self.client.post(url, json=payload, headers=self.pic()) as response:
            self.assertEqual(response.status, 422)
        self.gateway.plan_call.assert_awaited_once()

    async def test_video_between_animation_pages_survives_plan_edits_and_can_be_undone(self):
        self.plan.paired = lambda *_: {"online": True}
        self.gateway.plan_features[self.booth] = {"planMaterials"}
        doc = {"id": "service", "name": "Service", "revision": "2", "segments": [{"id": "talk", "name": "Talk",
               "items": [{"id": "notice", "libraryCategory": "PPT", "durationSeconds": 1200,
                          "presentation": {"name": "Slides", "presentationId": "deck"}}]}]}
        snapshot = {"rundowns": [doc], "planCategories": True, "planProtocol": 59,
                    "presentations": [{"name": "Slides", "id": "deck", "revision": "8", "library": "PPT"}]}
        slides = [{"id": "canva-" + page, "enabled": True, "label": page} for page in ("1", "2", "2.1", "3")]
        deck = {"name": "Slides", "id": "deck", "library": "PPT", "groups": [{"id": "g", "slides": slides}]}

        async def exchange(booth, client, action=None, **kwargs):
            if action is None:
                return json.loads(json.dumps(snapshot)), "e"
            if callable(action):
                edit = action(snapshot)["editRundown"]
                self.assertEqual(edit["baseRevision"], doc["revision"])
                doc.update(edit["replace"])
                doc["revision"] = str(int(doc["revision"]) + 1)
                return {"done": {"revision": doc["revision"]}}, "e"
            if "listMedia" in action:
                return {"mediaShelf": {"assets": [{"name": "Testimony", "path": "private/movie.mp4", "video": True},
                                                  {"name": "Poster", "path": "poster.png"}]}}, "e"
            self.assertEqual(action, {"getPresentation": {"id": "deck"}})
            return {"presentation": {"revision": "8", "presentation": deck}}, "e"

        self.gateway.plan_exchange = exchange
        url = f"/plan/api/booths/{self.booth}/materials"

        async def post(action, expected=200, **extra):
            payload = {"action": action, "kind": "editRundown", "epoch": "e", "doc": "service",
                       "revision": doc["revision"], "item": "notice", "deck": "deck", "deckRevision": "8"} | extra
            async with self.client.post(url, json=payload, headers=self.pic()) as response:
                self.assertEqual(response.status, expected, await response.text())
                if expected == 200:
                    return await response.json()

        view = await post("view")
        self.assertEqual([t["index"] for t in view["tiles"]], [0, 2, 3])
        self.assertNotIn("private/movie", json.dumps(view))
        self.assertEqual(len(view["assets"]), 1)
        await post("insert", 422, to=1, key="private/movie.mp4", advance=True)
        await post("move", 409, deckRevision="7", **{"from": 1, "to": 2})
        await post("move", **{"from": 1, "to": 2})
        await post("insert", to=2, key=view["assets"][0]["key"], advance=True)
        before = await post("view")
        self.assertEqual([t.get("page") for t in before["tiles"]], [1, 3, None, 2])
        parts = doc["segments"][0]["items"]
        self.assertEqual(sum(p.get("durationSeconds", 0) for p in parts), 1200)
        self.assertEqual(len(set(p["sequenceId"] for p in parts)), 1)
        self.assertEqual(parts[2]["presentation"]["slideRange"]["firstSlideId"], "canva-2")
        self.assertEqual(parts[1]["media"]["playback"]["onEnd"], "MEDIA_END_NEXT")
        edit = {"id": "service", "baseRevision": doc["revision"], "replace": json.loads(json.dumps(doc))}
        edit["replace"]["segments"][0]["items"][0]["operatorNote"] = "Ready"
        saved = self.plan.prepare_edit("editRundown", edit, snapshot)["replace"]["segments"][0]["items"]
        self.assertEqual(saved[0]["presentation"], parts[0]["presentation"])
        self.assertEqual(saved[1]["sequenceId"], parts[1]["sequenceId"])
        await post("advance", item=parts[1]["id"], **{"from": 2, "advance": False})
        self.assertFalse((await post("view"))["tiles"][2]["advance"])
        removed = await post("remove", **{"from": 2})
        self.assertEqual(len(doc["segments"][0]["items"]), 1)
        await post("undo", 422, restore=removed["restore"] | {"content": "{}"})
        await post("undo", restore=removed["restore"])
        self.assertEqual((await post("view"))["tiles"][2]["clip"], parts[1]["id"])
        await post("undo", 409, revision="2", restore=removed["restore"])
        # Only a receipt for this specific version allows the attached clip.
        video = {"id": "a" * 32, "version": "b" * 32, "document": doc["id"], "item": "notice",
                 "name": "MP4 on this card.mp4", "mime": "video/mp4"}
        self.plan.assets.shelf = lambda _: [video]
        self.assertFalse(any(a.get("attached") for a in (await post("view"))["assets"]))
        video["arrived"] = 1
        with self.gateway.db:
            self.gateway.db.execute("INSERT INTO plan_speakers(code,booth,document,item) VALUES (?,?,?,?)",
                                    ("a555", self.booth, doc["id"], "notice"))
            self.gateway.db.execute("INSERT INTO plan_speaker_files VALUES(?,?,?,?)",
                                    ("a555", video["id"], video["version"], 1))
        requested = (await post("view"))["assets"][0]
        self.assertEqual(requested["after"], 1)
        key = requested["key"]
        params = {"to": 1, "advance": False, "key": key}
        response = ({"done": {"id": "approved/on-card.mp4"}}, "e")
        async def replace_during_import(*args, **kwargs):
            video["version"] = "c" * 32
            return response
        self.gateway.plan_call = replace_during_import
        await post("insert", 409, **params)
        self.gateway.plan_call = AsyncMock(return_value=response)
        await post("insert", 422, **params)
        latest = (await post("view"))["assets"][0]
        self.assertIsNone(latest["after"])
        params["key"] = latest["key"]
        added = await post("insert", **params)
        self.assertEqual(added["tiles"][1]["name"], "MP4 on this card")
        self.assertEqual(self.gateway.plan_call.await_args.args[2]["importPlanAttachment"]["version"], "c" * 32)
        doc["segments"][0]["items"][0]["level"] = "ITEM_LEVEL_TEMPLATE"
        await post("view", 422)

    async def test_canva_preparation_follows_only_its_own_booth_clock_even_offline(self):
        headers = {"Authorization": "Bearer " + self.agent}
        profile = {"name": "Booth", "passcode": "05315320", "enabled": True}
        async with self.client.ws_connect(f"/agent/control/{self.booth}", headers=headers) as control:
            for rate in ("60", "59.94", "29.97", "30", "unsupported"):
                await control.send_json(profile | {"frameRate": rate})
                self.assertEqual((await control.receive_json(timeout=2))["event"], "state")
                self.assertEqual(self.plan.canva.frame_rate(self.booth), rate if rate != "unsupported" else "30")
                self.assertEqual(self.plan.canva.frame_rate(self.other), "60")
        await self.client.close()
        self.gateway.db.close()
        await self.start()
        self.assertEqual(self.plan.canva.frame_rate(self.booth), "30")

    @unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "FFmpeg is required for Canva video")
    async def test_canva_announcements_export_only_the_selected_page_and_preserve_audio(self):
        from plan_canva_media import preview, probe
        ident = "canva-p" + "e" * 32
        packages = self.plan.canva
        work = Path(self.directory.name)
        # MJPEG and 48 kHz stereo PCM match the worker. Page two has two builds.
        movie = work / "002.mov"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", "color=blue:s=360x202:r=30:d=1",
                        "-f", "lavfi", "-i", "sine=duration=1:sample_rate=48000", "-c:v", "mjpeg", "-threads", "1",
                        "-ac", "2", "-c:a", "pcm_s16le", str(movie)], check=True)
        clip = movie.read_bytes()
        jpg = (Path(__file__).parent.parent / "ui/test/fixtures/media-poster.jpg").read_bytes()
        slides = [["1", len(jpg), len(jpg), 0], ["2", len(jpg), len(jpg), len(clip)], ["2.1", len(jpg), len(jpg), 0]]
        header = json.dumps({"slides": slides, "review": [], "id": ident, "version": 4, "url": "https://www.canva.com/design/a/b/view"})
        payload = header.encode() + b"\n" + jpg * 4 + clip + jpg * 2
        (work / "ready").write_bytes(payload)
        (packages.root / ident).write_bytes(payload)
        digest = hashlib.sha256(payload).hexdigest()
        self.plan.db.execute("INSERT INTO plan_canva VALUES (?,?,?,?,?,?,?,?)",
                             (ident, self.booth, "Pengumuman", "c"*64, "4", len(payload), digest, int(time.time())))
        self.plan.db.commit()
        choices = preview(work, ident, "Pengumuman")
        self.assertFalse(choices["pages"][0]["motion"])
        self.assertTrue(choices["pages"][1]["audio"])
        self.assertEqual(choices["pages"][1]["millis"], 2000)
        agent = {"Authorization": "Bearer " + self.agent}
        url = f"/agent/canva-preview/{self.booth}"
        self.assertEqual((await self.client.post(url, json={})).status, 404)
        with patch.object(packages, "worker", "/example"), patch.object(packages, "prepare", AsyncMock(return_value=choices)):
            reply = await self.client.post(url, json={"url": "https://canva.link/public"}, headers=agent)
            self.assertEqual(reply.status, 200, await reply.text())
            task = (await reply.json())["pending"]
            ready = await self.client.get(url + "/" + task, headers=agent)
            self.assertEqual(await ready.json(), choices)
        source = {"package": ident, "page": 1, "video": False}
        route = self.base + "/canva"
        local = await self.upload(jpg, "Pengumuman · 1.jpg")
        file = await self.client.post(route, json=source, headers=self.pic())
        self.assertEqual(file.status, 201, await file.text())
        linked = await file.json()
        self.assertEqual(linked["digest"], local["digest"])
        self.assertNotEqual(linked["id"], local["id"])
        self.assertNotIn("canva", linked)
        repeated = await self.client.post(route, json=source, headers=self.pic())
        self.assertEqual((await repeated.json())["id"], linked["id"])
        endpoint = f"/agent/canva-media/{self.booth}"
        self.assertEqual((await self.client.post(endpoint, json=source, headers={})).status, 404)
        self.assertEqual((await self.client.post(endpoint, json=source | {"video": True}, headers=agent)).status, 422)
        source.update(video=True, page=2)
        response = await self.client.post(endpoint, json=source, headers=agent)
        video = await response.read()
        self.assertEqual(response.status, 200, video[:100])
        self.assertEqual(json.loads(response.headers["X-Canva-Origin"])["version"], 4)
        self.assertTrue(json.loads(response.headers["X-Canva-Origin"])["audio"])
        self.assertEqual(response.headers["X-Media-SHA256"], hashlib.sha256(video).hexdigest())
        output = work / "video.mp4"
        output.write_bytes(video)
        duration, audio = probe(output)
        self.assertTrue(audio)
        self.assertAlmostEqual(duration, 2000, delta=110)
        self.assertFalse(list(self.plan.assets.root.glob("*.part")))

    async def test_offline_pic_can_attach_before_booth_knows_the_card_or_canva(self):
        db = self.plan.db
        path = f"/plan/api/booths/{self.booth}/plans"
        service = {"id": "service", "revision": "1", "name": "Sunday",
                   "segments": [{"id": "talk", "name": "Talk", "items": []}]}
        snapshot = {"rundowns": [service], "templates": [], "presentations": [], "features": ["pptx"],
                    "epoch": "first", "planCategories": True, "planProtocol": 42}
        db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?", (json.dumps(snapshot), self.booth))
        ident = "canva-p" + "c"*32
        db.execute("INSERT INTO plan_canva VALUES (?,?,?,?,?,?,?,?)",
                   (ident, self.booth, "Slides", "a"*64, "1", 1, "b"*64, int(time.time())))
        db.commit()
        self.plan.canva.worker = "/ready"
        initial = await (await self.client.get(path, headers=self.pic())).json()
        self.assertFalse(initial["confirmed"])
        self.assertIn("serverCanva", initial["features"])
        self.assertNotIn("planMaterials", initial["features"])
        cards = [{"id": "notice", "libraryCategory": "PPT", "placeholder": "Handout"},
                 {"id": "slides", "libraryCategory": "PPT", "presentation": {"presentationId": ident}}]
        draft = service | {"segments": [service["segments"][0] | {"items": cards}]}
        payload = {"kind": "editRundown", "epoch": "first",
                   "edit": {"id": "service", "baseRevision": "1", "replace": draft}}
        reply = await self.client.post(path, headers=self.pic(), json=payload)
        self.assertTrue((await reply.json())["queued"])
        await self.upload(b"%PDF-1.7\n%%EOF", "Handout.pdf")
        waiting = await (await self.client.get(path, headers=self.pic())).json()
        self.assertIsNone(waiting["attachments"][0]["arrived"])
        self.assertEqual(waiting["presentations"], [])
        keys = (self.booth, "service", "notice")
        with self.assertRaises(web.HTTPConflict):
            await self.plan.assets.verify_card(None, {"online": False}, keys, pic="gkbj:another")
        row = db.execute("SELECT * FROM plan_pending WHERE booth=?", (self.booth,)).fetchone()
        with self.assertRaises(web.HTTPServiceUnavailable):
            self.plan.authorized_replay(row, snapshot)
        self.gateway.plan_features[self.booth] = {"canvaPackages"}
        accepted = self.plan.authorized_replay(row, snapshot)["editRundown"]["replace"]["segments"][0]
        self.assertEqual(accepted["items"][1]["presentation"]["presentationId"], ident)
        self.assertEqual(accepted["items"][0]["id"], "notice")

    async def test_canva_worker_packages_are_scoped_and_retryable_until_received(self):
        from plan_assets import MAX_BOOTH
        ident = "canva-p" + "f" * 32
        payload = b"only for the selected booth"
        digest = hashlib.sha256(payload).hexdigest()
        packages = self.plan.canva
        (packages.root / ident).write_bytes(payload)
        self.plan.db.execute("INSERT INTO plan_canva VALUES (?,?,?,?,?,?,?,?)",
                             (ident, self.booth, "Sermon", "c"*64, "4", len(payload), digest, 1))
        snapshot = {"rundowns": [{"segments": [{"items": [{"presentation": {"presentationId": ident}}]}]}],
                    "presentations": [], "features": ["canvaPackages"]}
        self.plan.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?", (json.dumps(snapshot), self.booth))
        self.plan.db.commit()
        packages.worker = "/ready"
        self.assertTrue(packages.available(self.booth, False))
        self.assertFalse(packages.available(self.other, False))
        self.assertEqual(packages.include(self.other, snapshot), snapshot)
        self.assertEqual(packages.include(self.booth, snapshot)["presentations"][0]["id"], ident)
        self.assertEqual(self.plan.assets.available_bytes(self.booth), MAX_BOOTH - len(payload))
        self.assertEqual(snapshot["presentations"], [])
        headers = {"Authorization": "Bearer " + self.agent}
        for booth, key, auth, expected in (
            (self.booth, ident, self.pic(), 401), (self.other, ident, headers, 404),
            (self.booth, "c"*64+"-3", headers, 404), (self.booth, "c"*64+"-4", headers, 200),
            (self.booth, ident, headers, 200),
        ):
            async with self.client.get(f"/agent/plan-canva/{booth}/{key}", headers=auth) as response:
                self.assertEqual(response.status, expected)
                if expected == 200:
                    self.assertEqual(response.headers["X-Canva-SHA256"], digest)
                    self.assertEqual(await response.read(), payload)
        snapshot["presentations"] = [{"id": ident}]
        self.plan.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?", (json.dumps(snapshot), self.booth))
        packages.last_cleanup = 0
        packages.cleanup()
        self.assertFalse((packages.root / ident).exists())
        self.assertEqual(self.plan.assets.available_bytes(self.booth), MAX_BOOTH)

    async def test_pptx_edit_keeps_one_attachment_and_manual_replacement_wins(self):
        def pptx(text):
            package = io.BytesIO()
            with zipfile.ZipFile(package, "w") as z:
                z.writestr("[Content_Types].xml", b"presentationml.presentation.main+xml")
                z.writestr("ppt/presentation.xml", b"<presentation/>")
                z.writestr("ppt/slides/slide1.xml", f"<slide>{text}</slide>")
            return package.getvalue()

        self.gateway.plan_features[self.booth] = {"pptx"}
        original = await self.upload(pptx("title"), "Sermon.pptx")
        deck = f"plan-deck-{original['id']}-{original['version']}"
        route = f"/agent/plan-files/{self.booth}/edited/"
        headers = {"Authorization": f"Bearer {self.agent}", "X-File-Name": "Sermon.pptx",
                   "X-Base-Digest": original["digest"], "X-Plan-Document": "service", "X-Plan-Item": "notice"}
        async def save(data, status, target=deck, **overrides):
            async with self.client.put(route + target, data=data, headers=headers | overrides) as response:
                self.assertEqual(response.status, status, await response.text())
                if status < 300:
                    return await response.json()

        changed = pptx("new box")
        await save(changed, 401, Authorization="Bearer wrong")
        await save(changed, 409, **{"X-Base-Digest": "a" * 64})
        await save(b"bad", 415)
        result = await save(changed, 200)
        self.assertEqual(result["id"], original["id"])
        self.assertTrue(result["edited"])
        self.assertNotEqual(result["version"], original["version"])
        self.assertEqual(result["presentationId"], deck)
        retry = await save(changed, 200)
        self.assertEqual(retry["version"], result["version"])
        self.assertFalse((self.plan.assets.root / original["version"]).exists())
        self.assertEqual([f["presentationId"] for f in self.plan.assets.shelf(self.booth)], [deck])
        async with self.client.get(self.base + "/" + original["id"], headers=self.pic()) as r:
            self.assertEqual(await r.read(), changed)
        headers["X-Base-Digest"] = result["digest"]
        next_edit = await save(pptx("removed picture"), 200)
        await self.upload(pptx("manual update"), "Sermon.pptx", method="PUT",
                          route=self.base + "/" + result["id"], status=200,
                          **{"If-Match": '"' + next_edit["version"] + '"'})
        await save(pptx("stale"), 409)
        await save(changed, 409, **{"X-Base-Digest":original["digest"]})
        self.assertNotIn("edited", self.plan.assets.shelf(self.booth)[0])
        local = "deck-" + "b" * 16
        await save(changed, 409, local)
        snapshot = {"rundowns": [{"id": "service", "segments": [{"items": [
            {"id": "notice", "presentation": {"presentationId": local}}]}]}]}
        self.gateway.db.execute("UPDATE plan_snapshots SET payload=? WHERE booth=?", (json.dumps(snapshot), self.booth))
        created = await save(changed, 201, local)
        self.assertEqual(created["presentationId"], local)
        self.assertEqual(len(self.plan.assets.shelf(self.booth)), 2)

    def test_speaker_practice_keeps_new_slides_after_a_partial_order(self):
        deck = "plan-deck-current"
        first, second, third, last = [f"{deck}-s{n}" for n in range(1, 5)]
        report = {"pages": 4, "hidden": [2], "builds": [[False], [False], [False], [False, False]]}
        bounds = {"slideOrder": [third, first]}
        cards = [{"id": "talk", "presentation": {"presentationId": deck, "slideRange": bounds}}]

        def practice():
            result = {"files": [{"name": "talk.pptx", "version": "new", "check": report}]}
            self.plan.speakers.running_order(result, cards, deck)
            return result

        self.assertEqual([(p["n"], p["step"]) for p in practice()["order"]], [(3, 1), (1, 1), (4, 1), (4, 2)])
        bounds.update(firstSlideId=first, lastSlideId=last)
        self.assertEqual([p["n"] for p in practice()["order"]], [1, 4])
        bounds["lastSlideId"] = second
        self.assertEqual([p["n"] for p in practice()["order"]], [1])
        bounds["lastSlideId"] = "removed"
        self.assertTrue(practice()["orderPending"])

    async def test_edited_speaker_deck_keeps_the_placed_slides_and_video(self):
        _, code, path = await self.speaker()
        self.gateway.plan_features[self.booth] = {"pptx"}
        deck_files = Path(__file__).resolve().parents[1] / "tools/pptx-bench/decks"
        original = (deck_files / "speaker-embedded.pptx").read_bytes()
        changed = (deck_files / "speaker-missing.pptx").read_bytes()
        speakers = self.plan.speakers
        def inspect(file, kind, *_):
            return {"pages":8, "keys":[file.name + str(i) for i in range(8)], "steps":13,
                    "clips":int(kind=="mp4"), "warnings":[]}
        with patch("rehearsal.inspect", side_effect=inspect):
            await self.upload(original,"Sermon.pptx",route=path+"/file")
            async with asyncio.timeout(4):
                while not speakers.files(code):
                    await asyncio.sleep(.01)
            deck, before = speakers.source(code)
            await self.upload(b"\x00\x00\x00\x18ftypmp42xxxx","Test.mp4",route=path+"/file",
                              **{"X-After-Slide":"5"})
            route = f"/agent/plan-files/{self.booth}/edited/{deck}"
            headers = {"Authorization":f"Bearer {self.agent}", "X-File-Name":"Edited.pptx",
                       "X-Base-Digest":hashlib.sha256(original).hexdigest()}
            async with self.client.put(route, data=changed, headers=headers) as r:
                self.assertEqual(r.status, 200, await r.text())
                result = await r.json()
            self.assertNotIn(result["version"], before)
            self.assertEqual(result["name"], "Sermon.pptx")
            self.assertEqual(speakers.source(code), (deck,[result["version"]]))
            self.assertEqual([f["after_page"] for f in speakers.files(code)], [None,5])
            self.assertIsNone(self.gateway.db.execute(
                "SELECT 1 FROM plan_anchor_updates WHERE code=?", (code,)).fetchone())
            self.assertIsNone(self.gateway.db.execute(
                "SELECT 1 FROM plan_revisions WHERE code=?", (code,)).fetchone())

    async def test_web_presentations_require_active_control_and_a_saved_card_throughout_transfer(self):
        token = secrets.token_urlsafe(32)
        key = self.gateway.digest("browser", "", token)
        connection = SimpleNamespace(closed=False)
        grant = Grant(self.booth, int(time.time()) + 60, "Web", "", "", active=connection, target=connection,
                      control_epoch=5, operating=True)
        self.gateway.grants[key] = grant
        self.gateway.control_booths[self.booth] = 5
        self.gateway.plan_file_booths.add(self.booth)
        service = {"id": "service", "segments": [{"items": [{"id": "notice"}]}]}
        self.gateway.plan_exchange = AsyncMock(return_value=({"rundowns": [service]}, {}))
        route = "/access/documents/service/items/notice/attachments"
        headers = {"Cookie": f"{WEB_COOKIE}={token}", "Origin": self.gateway.origin}
        pdf = b"%PDF-1.7\n" + b"0" * 128 + b"\n%%EOF"
        await self.upload(pdf, "Sermon.pdf", route=route.replace("/notice/", "/wrong/"), status=409, **headers)
        await self.upload(pdf, "Sermon.pdf", route=route, status=403, **(headers | {"Origin": "https://example.org"}))
        await self.upload(b"garbage", "Sermon.pdf", route=route, status=415, **headers)
        doc = await self.upload(pdf, "Sermon.pdf", route=route, **headers)
        self.assertEqual((doc["document"], doc["item"]), ("service", "notice"))
        self.assertEqual(self.gateway.rows(self.booth)[0]["source"], "mypresenter_web_control")
        package = io.BytesIO()
        with zipfile.ZipFile(package, "w") as z:
            z.writestr("[Content_Types].xml", b"presentationml.presentation.main+xml")
            z.writestr("ppt/presentation.xml", b"<presentation/>")
            z.writestr("ppt/slides/slide1.xml", b"<slide/>")
        await self.upload(package.getvalue(), "Message.pptx", route=route, status=415, **headers)
        self.gateway.plan_features[self.booth] = {"pptx"}
        await self.upload(package.getvalue(), "Message.pptx", route=route, **headers)
        png = b"\x89PNG\r\n\x1a\n" + bytes(16)
        await self.upload(png, "Poster.png", route=route, status=415, **headers)
        service["segments"][0]["items"].append({"id": "poster", "libraryCategory": "Media", "placeholder": "Poster"})
        poster = await self.upload(png, "Poster.png", route=route.replace("/notice/", "/poster/"), **headers)
        self.assertEqual((poster["item"], poster["mime"]), ("poster", "image/png"))
        await self.upload(pdf, "Sermon.pdf", route=route.replace("/notice/", "/poster/"), status=415, **headers)

        async def lose_control(_):
            grant.operating = False

        self.plan.assets.scan = lose_control
        await self.upload(pdf, "Lost.pdf", route=route, status=403, **headers)
        self.assertEqual({x["name"] for x in self.plan.assets.shelf(self.booth)}, {"Message.pptx", "Poster.png", "Sermon.pdf"})
        self.assertFalse(list(self.plan.assets.root.glob("*.part")))
        self.gateway.grants.clear()

    async def test_web_library_media_needs_control_and_reaches_its_booth_once(self):
        token = secrets.token_urlsafe(32)
        key = self.gateway.digest("browser", "", token)
        connection = SimpleNamespace(closed=False)
        grant = Grant(self.booth, int(time.time()) + 60, "Web", "", "", active=connection, target=connection,
                      control_epoch=5, operating=True)
        self.gateway.grants[key] = grant
        self.gateway.control_booths[self.booth] = 5
        self.gateway.plan_file_booths.add(self.booth)
        route = "/access/media"
        headers = {"Cookie": f"{WEB_COOKIE}={token}", "Origin": self.gateway.origin}
        root = self.plan.assets.root
        before = set(root.iterdir())
        png = b"\x89PNG\r\n\x1a\n" + bytes(64)
        await self.upload(png, "Latar.png", route=route, status=403, **(headers | {"Origin": "https://example.org"}))
        await self.upload(b"%PDF-1.7\n" + bytes(64) + b"\n%%EOF", "Sermon.pdf", route=route, status=415, **headers)
        await self.upload(b"garbage", "Latar.png", route=route, status=415, **headers)
        first = await self.upload(png, "Lama.png", route=route, **headers)
        staged = await self.upload(png + b"1", "Latar.png", route=route, **headers)
        self.assertEqual(staged["name"], "Latar.png")
        # A newer file replaces one the booth has not fetched.
        self.assertEqual(len(set(root.iterdir()) - before), 1)
        pull = f"/agent/library-media/{self.booth}"
        agent = {"Authorization": "Bearer " + self.agent}

        async def fetch(body, status, auth=agent):
            async with self.client.post(pull, json=body, headers=auth) as response:
                self.assertEqual(response.status, status)
                return response.headers, await response.read()

        await fetch(staged, 404, auth={})
        await fetch({"upload": first["upload"]}, 404)
        head, data = await fetch({"upload": staged["upload"]}, 200)
        self.assertEqual(data, png + b"1")
        self.assertEqual(unquote(head["X-Media-Name"]), "Latar.png")
        self.assertEqual(head["X-Media-SHA256"], hashlib.sha256(png + b"1").hexdigest())
        await fetch({"upload": staged["upload"]}, 404)
        self.assertEqual(set(root.iterdir()), before)
        self.assertEqual(self.gateway.rows(self.booth), [])

        async def lose_control(_):
            grant.operating = False

        self.plan.assets.scan = lose_control
        await self.upload(png, "Latar.png", route=route, status=403, **headers)
        self.assertEqual(set(root.iterdir()), before)
        self.gateway.grants.clear()

    async def test_handoff_is_scoped_and_keeps_the_last_complete_revision(self):
        pdf = b"%PDF-1.7\n" + b"0" * (300 * 1024) + b"\n%%EOF\n"
        name = "Khotbah – Siap.pdf"
        file = await self.upload(pdf, name)
        self.assertEqual((file["document"], file["item"], file["name"]), ("service", "notice", name))
        self.assertEqual(file["digest"], hashlib.sha256(pdf).hexdigest())
        uri = self.base + "/" + file["id"]
        self.assertEqual((await self.upload(pdf, name, status=200))["id"], file["id"])
        async with self.client.get(uri, headers=self.pic(Range="bytes=0-7")) as response:
            self.assertEqual(response.status, 206)
            self.assertEqual(await response.read(), pdf[:8])
            self.assertEqual(response.headers["X-Content-Type-Options"], "nosniff")
            self.assertTrue(response.headers["Content-Disposition"].startswith("attachment;"))
        for route, headers, status in (
            (uri, {}, 401),
            (uri.replace(self.booth, self.other), self.pic(), 404),
            (uri.replace("/notice/", "/other/"), self.pic(), 404),
        ):
            async with self.client.get(route, headers=headers) as response:
                self.assertEqual(response.status, status)
        await self.upload(pdf, "../x.pdf", status=400)
        await self.upload(pdf, name, route=self.base.replace("/notice/", "/unsaved/"), status=409)
        match = {"If-Match": '"' + file["version"] + '"'}
        await self.upload(b"<html>pretends to be a pdf</html>", name, route=uri, method="PUT", status=415, **match)
        async with self.client.get(uri, headers=self.pic()) as response:
            self.assertEqual(await response.read(), pdf)
        replacement = pdf + b"\n"
        newer = await self.upload(replacement, "Khotbah revisi.pdf", route=uri, method="PUT", status=200, **match)
        self.assertEqual(newer["id"], file["id"])
        async with self.client.get(uri + "?version=" + file["version"], headers=self.pic()) as response:
            self.assertEqual(response.status, 409)
        async with self.client.get(uri + "?version=" + newer["version"], headers=self.pic()) as response:
            self.assertEqual(await response.read(), replacement)
        await self.upload(pdf, name, route=uri, method="PUT", status=409, **match)
        self.assertFalse(list(self.plan.assets.root.glob("*.part")))

        await self.client.close()
        self.gateway.db.close()
        await self.start()
        async with self.client.get(uri, headers=self.pic()) as response:
            self.assertEqual(await response.read(), replacement)
        async with self.client.get(f"/plan/api/booths/{self.booth}/plans", headers=self.pic()) as response:
            snapshot = await response.json()
            self.assertFalse(snapshot["confirmed"])
            self.assertEqual(snapshot["attachments"], [newer | {"arrived": None}])
        endpoint = f"/agent/plan-files/{self.booth}/{newer['id']}/{newer['digest']}"
        device = {"Authorization": "Bearer " + self.agent}
        async with self.client.get(endpoint, headers=device) as response:
            self.assertEqual(response.status, 401)
        ticket = self.plan.assets.ticket(self.booth, newer["id"], newer["digest"], newer["version"],
                                         str(int(time.time()) + 60))
        device["X-Plan-File-Ticket"] = ticket
        async with self.client.get(endpoint, headers=device) as response:
            self.assertEqual(await response.read(), replacement)
        self.plan.assets.inflight[self.booth] = (int(time.time()) + 60, newer["id"], newer["version"])
        async with self.client.post(endpoint + "/receipt", headers=device | {"X-Plan-File-Result": "failed"}) as response:
            self.assertEqual(response.status, 204)
            self.assertEqual(self.plan.assets.shelf(self.booth), [newer | {"arrived": None, "downloadFailed": True}])
        async with self.client.post(endpoint + "/receipt", headers=device | {"X-Plan-File-Result": "confirmed"}) as response:
            self.assertEqual(response.status, 204)
            self.assertGreater(self.plan.assets.shelf(self.booth)[0]["arrived"], 0)
            self.assertNotIn("downloadFailed", self.plan.assets.shelf(self.booth)[0])
        async with self.client.get(endpoint, headers=self.pic()) as response:
            self.assertEqual(response.status, 401)

    async def test_push_requires_the_uploaders_confirmed_version_and_uses_their_booth_alias(self):
        from unittest.mock import MagicMock
        endpoint = "/plan/api/me/notifications"
        db = self.gateway.db
        headers = {"X-MyPlan-Client": "native", "Authorization": "Bearer " + self.session}
        session = self.gateway.digest("pic-device", "gkbj", self.session)
        with db:
            db.execute("INSERT INTO plan_sessions VALUES (?,?,?,?,?)",
                       (session, "gkbj", "pic", "PIC", int(time.time()) + 600))
            db.execute("UPDATE pairings SET alias='Aula Utama' WHERE booth=?", (self.booth,))
            db.execute("UPDATE booths SET name='Kapel' WHERE id=?", (self.other,))
            db.execute("INSERT INTO plan_access VALUES ('gkbj','someone')")
            db.execute("INSERT INTO plan_sessions VALUES ('other','gkbj','someone','A',-1)")
            db.execute("INSERT INTO pairings(account,booth) VALUES ('gkbj:someone',?)", (self.booth,))
            db.execute("INSERT INTO plan_devices VALUES ('other',?,'other','phone',1,0)", (self.booth,))
            db.execute("INSERT INTO plan_push_devices VALUES ('other','ExpoPushToken[otherUser]',NULL,NULL,'en')")
        self.assertEqual((await self.client.get("/plan/api/booths", headers=headers)).status, 200)
        token = "ExpoPushToken[testFixture]"
        response = await self.client.put(endpoint, headers=headers, json={"endpoint": token, "language": "id"})
        self.assertEqual(response.status, 200)
        self.assertTrue((await response.json())["enabled"])

        async def receipt(booth, file, result="confirmed", status=204):
            route = f"/agent/plan-files/{booth}/{file['id']}/{file['digest']}/receipt"
            ticket = self.plan.assets.ticket(booth, file["id"], file["digest"], file["version"],
                                            str(int(time.time()) + 120))
            reply = await self.client.post(route, headers={"Authorization": "Bearer " + self.agent,
                "X-Plan-File-Ticket": ticket, "X-Plan-File-Result": result})
            self.assertEqual(reply.status, status)

        http = MagicMock()
        res = http.post.return_value.__aenter__.return_value
        res.status = 200
        res.json = AsyncMock(return_value={"data": {"status": "ok"}})
        push = self.plan.assets.push
        deliver = push.deliver
        async def dispatch(_, row):
            return await deliver(http, row)
        with patch.object(push, "deliver", side_effect=dispatch):
            original = await self.upload(b"%PDF-1.7\n1\n%%EOF", "Renungan.pdf")
            await receipt(self.booth, original, "failed")
            http.post.assert_not_called()
            await receipt(self.booth, original)
            await receipt(self.booth, original)
            http.post.assert_called_once()
            first = http.post.call_args.kwargs["json"]
            self.assertEqual((first["to"], first["title"], first["body"]),
                             (token, "Aula Utama selesai mengunduh berkas", "Renungan.pdf"))
            second = await self.upload(b"%PDF-1.7\n2\n%%EOF", "Renungan.pdf", method="PUT",
                                       route=self.base + "/" + original["id"], status=200,
                                       **{"If-Match": '"' + original["version"] + '"'})
            await receipt(self.booth, original, status=404)
            await receipt(self.booth, second)
            self.assertEqual(http.post.call_count, 2)
            other = await self.upload(b"%PDF-1.7\n3\n%%EOF", "Lain.pdf",
                                      route=self.base.replace(self.booth, self.other))
            await receipt(self.other, other)
            self.assertEqual(http.post.call_count, 3)
            self.assertEqual(http.post.call_args.kwargs["json"]["title"], "Kapel selesai mengunduh berkas")
            with db:
                db.execute("UPDATE plan_devices SET revoked=1 WHERE booth=? AND session=?", (self.booth, session))
            last = await self.upload(b"%PDF-1.7\n4\n%%EOF", "Privat.pdf")
            await receipt(self.booth, last)
            self.assertEqual(http.post.call_count, 3)
            self.assertEqual((await self.client.delete(endpoint, headers=headers)).status, 200)
            self.assertIsNone(db.execute("SELECT 1 FROM plan_push_devices WHERE session=?", (session,)).fetchone())

    async def test_browser_push_encrypts_the_receipt_and_only_accepts_supported_services(self):
        import base64
        import http_ece
        from cryptography.hazmat.primitives.asymmetric import ec
        from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
        from unittest.mock import MagicMock
        def encode(data):
            return base64.urlsafe_b64encode(data).rstrip(b"=").decode()
        endpoint = "/plan/api/me/notifications"
        auth = secrets.token_bytes(16)
        key = ec.generate_private_key(ec.SECP256R1())
        register = {"endpoint": "https://example.org/delivery", "language": "en", "auth": encode(auth),
                    "p256dh": encode(key.public_key().public_bytes(Encoding.X962, PublicFormat.UncompressedPoint))}
        reply = await self.client.put(endpoint, headers=self.pic(), json=register)
        self.assertEqual(reply.status, 400)
        register["endpoint"] = "https://fcm.googleapis.com/fcm/send/sample"
        reply = await self.client.put(endpoint, headers=self.pic(), json=register)
        self.assertEqual(reply.status, 200)
        http = MagicMock()
        http.post.return_value.__aenter__.return_value.status = 201
        self.plan.origin = "https://plan.gkbj.org"
        row = dict(register, name="Info.pdf", booth_name="Hall B")
        self.assertEqual(await self.plan.assets.push.deliver(http, row), 201)
        args = http.post.call_args.kwargs
        self.assertFalse(args["allow_redirects"])
        clear = http_ece.decrypt(args["data"], private_key=key, auth_secret=auth, version="aes128gcm")
        self.assertEqual(json.loads(clear), {"title": "Hall B downloaded a file", "body": "Info.pdf"})

    async def test_booth_receives_confirmation_before_the_next_file_offer(self):
        await self.upload(b"%PDF-1.7\n1\n%%EOF", "First.pdf")
        await self.upload(b"%PDF-1.7\n2\n%%EOF", "Second.pdf")
        offers = []
        released = asyncio.Event()
        async def offer(message):
            if offers:
                # The Rust downloader cannot take offers until its POST returns.
                await asyncio.wait_for(released.wait(), 2)
            offers.append(message["transfer"])
        control = SimpleNamespace(send_json=offer, closed=False)
        assets = self.plan.assets
        await assets.kick(self.booth, control)
        first = offers[0]
        route = f"/agent/plan-files/{self.booth}/{first['id']}/{first['digest']}/receipt"
        headers = {"Authorization": "Bearer " + self.agent, "X-Plan-File-Ticket": first["ticket"],
                   "X-Plan-File-Result": "confirmed"}
        with patch.dict(self.gateway.controls, {self.booth: control}):
            async with self.client.post(route, headers=headers) as reply:
                self.assertEqual(reply.status, 204)
                await reply.read()
                released.set()
            for _ in range(40):
                if len(offers) > 1:
                    break
                await asyncio.sleep(0.025)
        self.assertEqual(len(offers), 2)
        self.assertNotEqual(offers[0]["id"], offers[1]["id"])
        self.assertEqual(assets.inflight[self.booth][1], offers[1]["id"])

    async def test_delete_only_the_selected_version_and_notify_only_its_booth(self):
        file = await self.upload(b"%PDF-1.4\n%%EOF\n", "Slides.pdf")
        endpoint = self.base + "/" + file["id"]
        match = {"If-Match": '"' + file["version"] + '"'}
        with self.gateway.db:
            self.gateway.db.execute("INSERT INTO plan_asset_receipts VALUES (?,?,?)",
                                    (file["id"], file["version"], int(time.time())))
        self.plan.assets.inflight[self.booth] = (int(time.time()) + 600, file["id"], file["version"])
        updated = await self.upload(b"%PDF-1.7\n%%EOF\n", "Slides.pdf", route=endpoint, method="PUT", status=200, **match)
        self.assertNotIn(self.booth, self.plan.assets.inflight)
        self.assertIsNone(self.plan.assets.shelf(self.booth)[0]["arrived"])
        async with self.client.delete(endpoint, headers=self.pic(**match)) as response:
            self.assertEqual(response.status, 409)
        match["If-Match"] = '"' + updated["version"] + '"'
        async with self.client.delete(endpoint.replace(self.booth, self.other), headers=self.pic(**match)) as response:
            self.assertEqual(response.status, 404)
        async with self.client.delete(endpoint, headers=self.pic(**match)) as response:
            self.assertEqual(response.status, 204)
        self.assertEqual(self.plan.assets.shelf(self.booth), [])
        self.assertFalse((self.plan.assets.root / updated["version"]).exists())
        self.plan.assets.removed_at_booth(self.other, [file["id"]])
        self.assertEqual(self.gateway.db.execute("SELECT count(*) FROM plan_asset_removals").fetchone()[0], 1)
        self.plan.assets.removed_at_booth(self.booth, [file["id"]])
        self.assertEqual(self.gateway.db.execute("SELECT count(*) FROM plan_asset_removals").fetchone()[0], 0)

    async def test_scanner_rejection_never_replaces_a_confirmed_attachment(self):
        pdf = b"%PDF-1.7\n%%EOF\n"
        self.plan.assets.require_scan = True
        await self.upload(pdf, "Khotbah.pdf", status=503)
        scanner = Path(self.directory.name) / "clamdscan"
        scanner.write_text('#!/bin/sh\n[ "$1" = "--stream" ] && [ -s "$4" ] || exit 2\n')
        scanner.chmod(0o700)
        self.plan.assets.scanner = str(scanner)
        file = await self.upload(pdf, "Khotbah.pdf")
        endpoint = self.base + "/" + file["id"]
        scanner.write_text("#!/bin/sh\nexit 2\n")
        await self.upload(pdf + b"\n", "Khotbah.pdf", route=endpoint, method="PUT", status=503,
                          **{"If-Match": '"' + file["version"] + '"'})
        scanner.write_text("#!/bin/sh\nexit 1\n")
        await self.upload(pdf + b"\n", "Khotbah.pdf", route=endpoint, method="PUT", status=422,
                          **{"If-Match": '"' + file["version"] + '"'})
        async with self.client.get(endpoint, headers=self.pic()) as response:
            self.assertEqual(await response.read(), pdf)
        self.assertFalse(list(self.plan.assets.root.glob("*.part")))

    async def test_booth_cannot_attach_a_file_to_a_pic_card(self):
        route = f"/agent/plan-files/{self.booth}/documents/service/items/notice"
        bytes_ = b"%PDF-1.7\n%%EOF\n"
        headers = {"Authorization": "Bearer " + self.agent, "X-File-Name": quote("Khotbah + Catatan.pdf")}
        async with self.client.post(route, data=bytes_, headers=headers) as r:
            self.assertEqual(r.status, 404)
        self.assertEqual(self.plan.assets.shelf(self.booth), [])

    async def test_remote_draft_never_restores_over_new_files_after_discard_live_or_repairing(self):
        _, code, path = await self.speaker()
        self.gateway.plan_features[self.booth] = {"planMaterials"}
        origin = {"Origin": self.origin}
        async def scope():
            return (await (await self.client.get(path)).json()).get("uploadScope")
        first = await scope()
        self.assertTrue(first)
        self.assertEqual(first, await scope())
        pic = b"\x89PNG\r\n\x1a\n"
        batch = "f"*64
        async def part(ticket, status, digest=hashlib.sha256(pic).hexdigest()):
            await self.upload(pic, "a.png", route=path+"/file", status=status,
                              **{"X-Slide-Scope":ticket, "X-Slide-Batch":batch, "X-Slide-Digest":digest,
                                 "X-Slide-Index":"0", "X-Slide-Count":"2"})
        with patch("rehearsal.inspect",return_value={"pages":1,"keys":["1"],"steps":1,"warnings":[]}):
            await part(first, 409, "0"*64)
            await part(first, 201)
            await part(first, 409)
            self.assertEqual(len(self.plan.speakers.parts(code)),1)
            result = await self.client.post(path+"/options",headers=origin,json={"discard":batch,"count":1})
            self.assertEqual(result.status,200)
            second = await scope()
            self.assertNotEqual(first, second)
            await part(first,409)
            self.plan.speakers.set_live(self.booth,"service")
            self.assertIsNone(await scope())
            self.plan.speakers.set_live(self.booth,"")
            third = await scope()
            self.assertNotEqual(second, third)
            self.assertEqual((await self.client.delete(path+"/device",headers=origin)).status,200)
            self.assertEqual((await self.client.post(path+"/device",headers=origin)).status,200)
            self.assertNotEqual(third,await scope())
            await part(third,409)
            self.assertFalse(self.plan.speakers.parts(code))

    async def test_guest_replaces_fifteen_images_as_one_resumable_set(self):
        _, code, path = await self.speaker()
        self.gateway.plan_features[self.booth] = {"planMaterials"}
        pic = b"\x89PNG\r\n\x1a\n"
        async def part(batch, index, status=201):
            return await self.upload(pic + f"{batch}-{index}".encode(), f"photo{index}.png",
                route=path+"/file", status=status, **{"X-Slide-Batch": batch*32, "X-Slide-Index":str(index),
                                                       "X-Slide-Count":"15"})
        async def ready():
            async with asyncio.timeout(4):
                while self.plan.speakers.parts(code):
                    await asyncio.sleep(.01)
            return (await (await self.client.get(path)).json())["files"]
        def inspect(path, kind, digest, *_):
            return {"pages":1, "keys":[digest], "steps":1, "clips":0, "warnings":[]}
        with patch("rehearsal.inspect",side_effect=inspect):
            for n in range(15):
                await part("a",n)
            before = await ready()
            self.assertEqual([f["name"] for f in before],[f"photo{i}.png" for i in range(15)])
            for n in range(9):
                await part("b",n)
            await part("b",10,409)
            state = await (await self.client.get(path)).json()
            self.assertEqual(len(state["upload"]["received"]),9)
            checked = sum(self.plan.rehearsal.report(p["version"])["state"] == "ok"
                          for p in self.plan.speakers.parts(code))
            self.assertLessEqual(state["upload"]["checked"], checked)
            self.assertEqual(state["files"],before)
            self.assertEqual(len(self.plan.assets.shelf(self.booth)),15)
            for n in range(9,15):
                await part("b",n)
            after = await ready()
            self.assertEqual(len(after),15)
            self.assertTrue({f["version"] for f in before}.isdisjoint(f["version"] for f in after))
            self.assertEqual({f["version"] for f in self.plan.assets.shelf(self.booth)},
                             {f["version"] for f in after})
            self.assertEqual((await self.client.get(path+"/"+before[0]["version"]+"/1")).status,404)
            await part("c",0)
            staged = self.plan.speakers.parts(code)[0]["id"]
            self.assertEqual((await self.client.get(self.base+"/"+staged,headers=self.pic())).status,404)
            for batch, count, status in (("b",1,409),("c",2,409),("c",1,200)):
                response = await self.client.post(path+"/options",headers=self.pic(),
                                                  json={"discard":batch*32,"count":count})
                self.assertEqual(response.status,status)
            self.assertEqual(await ready(),after)

    async def test_revised_slide_five_keeps_the_video_and_resolves_ambiguous_pages(self):
        from plan_materials import replace_slides
        _, code, path = await self.speaker()
        speakers = self.plan.speakers
        document = self.snapshot["rundowns"][0]
        document["revision"] = "8"
        segment = document["segments"][0]
        target = {}
        self.snapshot["presentations"] = []
        def inspect(path, kind, digest, *_):
            keys = path.read_bytes()[5:].decode().split() if kind=="pdf" else []
            return {"pages":len(keys), "keys":keys,"steps":len(keys),"clips":int(kind=="mp4"),"warnings":[]}

        async def send(keys):
            await self.upload(b"%PDF-"+keys.encode(),"Sermon.pdf",route=path+"/file")
            async with asyncio.timeout(3):
                while speakers.parts(code):
                    await asyncio.sleep(.01)
            deck = speakers.source(code)[0]
            self.snapshot["presentations"].append({"id":deck,"revision":"1","library":"PPT"})
            target[deck] = {"id":deck,"name":"Slides","library":"PPT","groups":[{"id":"g","slides":[
                {"id":deck+"-s"+str(n+1),"enabled":True} for n,_ in enumerate(keys.split())]}]}
            with self.gateway.db:
                self.gateway.db.execute("INSERT OR REPLACE INTO plan_asset_receipts SELECT id,blob,1 FROM plan_assets")
            return deck

        async def exchange(booth, client, action=None, **kwargs):
            if not action:
                return json.loads(json.dumps(self.snapshot)), "e"
            if callable(action):
                edit = action(self.snapshot)["editRundown"]
                document.update(edit["replace"])
                document["revision"] = str(int(document["revision"])+1)
                return {"done":{"revision":document["revision"]}}, "e"
            return {"presentation":{"revision":"1","presentation":target[action["getPresentation"]["id"]]}}, "e"

        self.gateway.plan_exchange = exchange
        with patch("rehearsal.inspect",side_effect=inspect):
            first = await send("1 2 3 4 5 6")
            await self.upload(b"\x00\x00\x00\x18ftypmp42xxxx","Sermon.mp4",route=path+"/file",
                              **{"X-After-Slide":"5"})
            video = speakers.files(code)[1]
            clip = f'myplan-{video["id"]}-{video["blob"]}'
            def part(key, bound, n):
                return {"id":key,"sequenceId":"group","libraryCategory":"PPT","presentation":{
                    "name":"Sermon","presentationId":first,"slideRange":{bound:first+"-s"+str(n)}}}
            segment["items"] = [part("notice","lastSlideId",5),
                {"id":clip,"sequenceId":"group","media":{"path":"private/sermon.mp4","standalone":True}},
                part("rest","firstSlideId",6)]
            second = await send("1 2 3 4 A B C 5 6")
            proposal = await (await self.client.get(path)).json()
            self.assertEqual(next(f for f in proposal["files"] if f["kind"]=="video")["after"],8)
            self.assertFalse(proposal["assigned"])
            row = self.gateway.db.execute("SELECT * FROM plan_revisions JOIN plan_speakers USING(code)").fetchone()
            await speakers.sync(row)
            sequence = document["segments"][0]["items"]
            self.assertEqual(sequence[0]["presentation"]["slideRange"]["lastSlideId"],second+"-s8")
            self.assertEqual(sequence[1]["id"],clip)
            self.assertEqual(sequence[2]["presentation"]["slideRange"]["firstSlideId"],second+"-s9")
            state = await (await self.client.get(path)).json()
            self.assertTrue(state["assigned"])
            self.assertTrue(state["files"][0]["placed"])
            self.assertEqual([p.get("n","video") for p in state["order"]], [*range(1,9),"video",9])
            self.assertNotIn("private/",json.dumps(state))
            self.assertNotIn("card", state["order"][0])
            third = await send("1 2 3 4 A 5 B C 5 6")
            data = {"doc":"service","item":"notice","target":third,"previous":second,"revision":"9"}
            result = await replace_slides(self.plan,self.booth,("myPlan","",""),data)
            self.assertEqual(result["resolve"][0]["id"],clip)
            self.assertEqual(result["resolve"][0]["candidates"],[6,9])
            self.assertEqual(sequence,document["segments"][0]["items"])
            speakers.set_live(self.booth,"service")
            with self.assertRaises(web.HTTPConflict):
                await replace_slides(self.plan,self.booth,("myPlan","",""),data | {"choices":{clip:9}})
            speakers.set_live(self.booth,"")
            await replace_slides(self.plan,self.booth,("myPlan","",""),data | {"choices":{clip:9}})
            self.assertEqual(document["segments"][0]["items"][0]["presentation"]["slideRange"]["lastSlideId"],third+"-s9")

    async def test_pic_replaces_speaker_pdf_and_live_defers_prepared_upload(self):
        _, code, path = await self.speaker()
        speakers = self.plan.speakers
        def inspect(path, kind, digest, *_):
            keys = path.read_bytes()[5:].decode().split() if kind=="pdf" else []
            return {"pages":len(keys), "keys":keys,"steps":len(keys),"clips":int(kind=="mp4"),"warnings":[]}
        with patch("rehearsal.inspect",side_effect=inspect):
            with patch.object(speakers, "settle"):
                await self.upload(b"%PDF-1 2 3 4 5 6","Slides.pdf",route=path+"/file")
                version = speakers.parts(code)[0]["version"]
                async with asyncio.timeout(3):
                    while self.plan.rehearsal.report(version)["state"] != "ok":
                        await asyncio.sleep(.01)
            speakers.set_live(self.booth,"service")
            speakers.resume(code)
            self.assertEqual(speakers.for_pic(self.booth)[0]["upload"]["checked"],1)
            self.assertFalse(speakers.files(code))
            speakers.set_live(self.booth,"")
            first = speakers.files(code)[0]
            old = speakers.source(code)[0]
            await self.upload(b"\x00\x00\x00\x18ftypmp42xxxx","Sermon.mp4",route=path+"/file",
                              **{"X-After-Slide":"5"})
            new = await self.upload(b"%PDF-1 2 3 4 A B C 5 6","Slides.pdf",method="PUT",status=200,
                                    route=self.base+"/"+first["id"],**{"If-Match":'"'+version+'"'})
            async with asyncio.timeout(3):
                while self.plan.rehearsal.report(new["version"])["state"] != "ok":
                    await asyncio.sleep(.01)
            self.assertEqual(speakers.source(code)[1],[new["version"]])
            self.assertEqual(speakers.files(code)[1]["after_page"],8)
            self.assertEqual(speakers.old_pages(code,old),list("123456"))
