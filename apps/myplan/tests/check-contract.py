"""Validate myPlan's OpenAPI contract against the registered routes and real HTTP traffic."""
import argparse
import asyncio
import copy
import hashlib
import json
import secrets
import socket
import tempfile
from pathlib import Path

from aiohttp import ClientSession, DummyCookieJar, web
from openapi_spec_validator import validate

from server import BOOTH, EXAMPLE, site
from test_plan_uploads import pdf
from wire_contract import PREFIX, ROOT, SPEC, check

B = "/booths/{id}/"
D = B+"documents/{doc}/"
C = D+"items/{item}/"
U = C+"uploads"
NATIVE = {"X-MyPlan-Client": "native"}


class Traffic:
    def __init__(self, client, operator_port):
        self.operator_port = operator_port
        self.client = client
        self.auth = NATIVE
        self.params = {"id": BOOTH, "doc": EXAMPLE["document"], "item": EXAMPLE["item"],
                       "stage": "verify", "upload": secrets.token_hex(16)}
        self.calls = 0

    async def request(self, method, path, body=None, *, headers=None, binary=None, **params):
        op = SPEC["paths"][path][method.lower()]
        extra = self.params | params
        url = PREFIX + path.format(**extra)
        args = {}
        if "requestBody" in op:
            if binary is None:
                check(op["requestBody"]["content"]["application/json"]["schema"], body)
                args["json"] = body
            else:
                args["data"] = binary
        else:
            assert body is None
        h = self.auth | (headers or {})
        for param in SPEC["paths"][path].get("parameters", []) + op.get("parameters", []):
            if param.get("in") == "path":
                check(param["schema"], extra[param["name"]])
            if param.get("required") and param.get("in") == "header":
                val = h[param["name"]]
                check(param["schema"], int(val) if param["schema"].get("type") == "integer" else val)
        async with self.client.request(method, url, headers=h, **args) as res:
            responses = op["responses"]
            if str(res.status) not in responses:
                detail = (await res.text())[:180] if res.status >= 400 else ""
                raise AssertionError(f"{op['operationId']} HTTP {res.status} {detail}")
            self.calls += 1
            if res.status == 204:
                return
            if res.content_type == "image/png":
                assert "image/png" in responses[str(res.status)]["content"]
                image = await res.read()
                assert image.startswith(b"\x89PNG\r\n\x1a\n")
                return image
            result = await res.json()
            try:
                check(responses[str(res.status)]["content"][res.content_type]["schema"], result)
            except AssertionError as error:
                raise AssertionError(f"{op['operationId']} {error}") from None
            return result

    async def operator(self, command=None):
        """Use the local myPresenter API independently of the myPlan tunnel."""
        async with self.client.ws_connect(f"http://127.0.0.1:{self.operator_port}/api") as ws:
            await ws.send_json({"hello": {"client": "operator", "protocolMajor": 1, "protocolMinor": EXAMPLE["protocol"]}})
            assert "welcome" in await ws.receive_json(timeout=10)
            snapshot = (await ws.receive_json(timeout=10))["snapshot"]
            if not command:
                return snapshot
            await ws.send_json({"request": {"id": "1", **command}})
            while True:
                frame = await ws.receive_json(timeout=10)
                if "response" in frame:
                    result = frame["response"]
                    assert "error" not in result, result.get("error", {}).get("message")
                    return result

    async def round_trip(self, epoch, bible):
        def fixture(name):
            return json.loads((ROOT/f"contracts/myplan/{name}.json").read_text())

        async def pic(kind, draft, revision):
            edit = {"id": draft["id"], "baseRevision": revision, "replace": draft}
            return await self.request("POST", B+"plans", {"kind": kind, "epoch": epoch, "edit": edit},
                                      headers={"Idempotency-Key": secrets.token_hex(16)})

        def same(expected, observed, path=""):
            if isinstance(expected, dict) and isinstance(observed, dict):
                assert expected.keys() == observed.keys(), (path, expected.keys() ^ observed.keys())
                for key in expected:
                    same(expected[key], observed[key], path+"."+key)
            elif isinstance(expected, list) and isinstance(observed, list):
                assert len(expected) == len(observed), path
                for i, (left, right) in enumerate(zip(expected, observed)):
                    same(left, right, f"{path}[{i}]")
            else:
                assert type(observed) is type(expected) and observed == expected, path

        doc = fixture("rundown")
        def saved(snapshot):
            return next(r for r in snapshot["rundowns"] if r["id"] == doc["id"])

        await self.operator({"editPresentation": {"id": "song", "baseRevision": "0",
                             "ops": [{"replace": fixture("lyrics")}]}})
        # Compare the complete booth document, including layers not exposed to a PIC.
        async def operator_song():
            result = await self.operator({"getPresentation": {"id": "song"}})
            return result["presentation"]["presentation"]

        original = await operator_song()
        route = B+"songs/{song}"
        song = await self.request("GET", route, song="song")
        assert song["editable"]
        assert "v1" in song["protectedSlideIds"]  # Booth note and fixed caption stay private.
        for copy_of_song in (song["presentation"], original):
            copy_of_song["groups"][0]["slides"][0]["lyricLanguages"]["translations"][0]["text"] = "A new morning"
        updated = await self.request("PUT", route, {"presentation": song["presentation"], "epoch": song["epoch"],
                                     "baseRevision": song["revision"], "source": song["source"]}, song="song")
        assert updated["revision"] == "2"
        same(original, await operator_song())
        reopened = await self.request("GET", route, song="song")
        same(song["presentation"], reopened["presentation"])

        # Growing a saved lyric must keep the original cues and repeated verse.
        # The new pages must still be editable from both ends after reopening.
        draft = reopened["presentation"]
        additions = fixture("lyric-additions")
        draft["groups"][0]["slides"].append(additions["slide"])
        draft["groups"].insert(1, additions["section"])
        draft["arrangements"][0]["groups"] = additions["order"]
        grown = await self.request("PUT", route, {"presentation": draft, "epoch": reopened["epoch"],
                                   "baseRevision": reopened["revision"], "source": reopened["source"]}, song="song")
        assert grown["revision"] == "3"
        booth = await operator_song()
        same(original["groups"][0]["slides"], booth["groups"][0]["slides"][:2])
        same(original["groups"][1], booth["groups"][2])
        same(draft["arrangements"][0]["groups"], booth["arrangements"][0]["groups"])
        assert not booth["groups"][1]["slides"][0].get("notes")
        pic_song = await self.request("GET", route, song="song")
        assert pic_song["editable"]
        same(draft, pic_song["presentation"])
        for doc_song in (booth, draft):
            doc_song["groups"][1]["slides"][0]["lyricLanguages"]["translations"][0]["text"] = "Your love"
        await self.operator({"editPresentation": {"id": "song", "baseRevision": "3",
                             "ops": [{"replace": booth}]}})
        returned = await self.request("GET", route, song="song")
        assert returned["editable"] and returned["revision"] == "4"
        same(draft, returned["presentation"])

        # A deliberate merge keeps the first slide and all repeated visits.
        merge = fixture("lyric-merge")
        song_id = merge["before"]["id"]
        await self.operator({"editPresentation": {"id": song_id, "baseRevision": "0",
                             "ops": [{"replace": merge["before"]}]}})
        stored = await self.request("GET", route, song=song_id)
        same(merge["before"], stored["presentation"])
        source = (await self.operator({"getPresentation": {"id": song_id}}))["presentation"]["presentation"]

        def with_booth_format(words):
            # Protobuf materializes slide sizes, rectangles and colors on import.
            # Newly split slides inherit the preceding slide's template.
            result = copy.deepcopy(source)
            original = result["groups"][0]["slides"]
            pages = []
            for page in words["groups"][0]["slides"]:
                template = original[1] if page["id"] == "second" else original[0]
                merged = copy.deepcopy(template)
                merged["id"] = page["id"]
                merged["elements"][0]["text"]["text"] = page["elements"][0]["text"]["text"]
                pages.append(merged)
            result["groups"][0]["slides"] = pages
            return result

        # First split the first slide between its two lines, keeping the old
        # second slide. Undo this cut, then join the two original slides.
        split = copy.deepcopy(merge["before"])
        split["groups"][0]["slides"] = merge["splitSlides"]
        for revision, (expected, removed) in enumerate(((split, []), (merge["before"], ["inserted"]),
                                                        (merge["after"], merge["mergedSlideIds"])), 2):
            body = {"presentation": expected, "epoch": stored["epoch"],
                    "baseRevision": stored["revision"], "source": stored["source"]}
            if removed:
                body["mergedSlideIds"] = removed
            change = await self.request("PUT", route, body, song=song_id)
            assert change["revision"] == str(revision)
            saved_song = (await self.operator({"getPresentation": {"id": song_id}}))["presentation"]["presentation"]
            same(with_booth_format(expected), saved_song)
            stored = await self.request("GET", route, song=song_id)
            assert stored["editable"]
            same(expected, stored["presentation"])
        saved_song["groups"][0]["slides"][0]["elements"][0]["text"]["text"] += "!"
        await self.operator({"editPresentation": {"id": song_id, "baseRevision": "4",
                             "ops": [{"replace": saved_song}]}})
        resumed = await self.request("GET", route, song=song_id)
        assert resumed["editable"] and resumed["revision"] == "5"
        operator_edit = copy.deepcopy(merge["after"])
        operator_edit["groups"][0]["slides"][0]["elements"][0]["text"]["text"] += "!"
        same(operator_edit, resumed["presentation"])

        # Delete the first slide on purpose. Both visits must now start on
        # the surviving cue. This is not a request to join the texts.
        delete_id = "delete-song"
        plain = merge["before"] | {"id": delete_id, "name": "Lagu siang"}
        await self.operator({"editPresentation": {"id": delete_id, "baseRevision": "0",
                             "ops": [{"replace": plain}]}})
        stored = await self.request("GET", route, song=delete_id)
        assert not stored.get("protectedSlideIds")
        original = (await self.operator({"getPresentation": {"id": delete_id}}))["presentation"]["presentation"]
        remaining = copy.deepcopy(plain)
        del remaining["groups"][0]["slides"][0]
        del original["groups"][0]["slides"][0]
        change = await self.request("PUT", route, {"presentation": remaining,
                                    "deletedSlideIds": merge["deletedSlideIds"], "epoch": stored["epoch"],
                                    "baseRevision": stored["revision"], "source": stored["source"]}, song=delete_id)
        assert change["revision"] == "2"
        same(original, (await self.operator({"getPresentation": {"id": delete_id}}))["presentation"]["presentation"])
        restored = await self.request("GET", route, song=delete_id)
        assert restored["editable"] and restored["revision"] == "2"
        same(remaining, restored["presentation"])

        await self.operator({"editRundown": {"id": doc["id"], "baseRevision": "0", "replace": doc}})
        same(doc, saved(await self.operator()))
        same(doc, saved(await self.request("GET", B+"plans")))
        # Only these edits may change. Defaults, protected layers and zeroes must survive.
        singing, reading = doc["segments"][0]["items"][1:3]
        singing.update(operatorNote="Dari PIC", sungLanguage="es")
        reading["liturgyText"] = "Naskah PIC\nAmin"
        doc["targetEndMinute"] = None
        await pic("editRundown", doc, "1")
        del doc["targetEndMinute"]
        doc["revision"] = "2"
        same(doc, saved(await self.operator()))
        doc["segments"][0]["items"][0]["clarification"]["answer"] = "Operator"
        singing["sungLanguage"] = "ko"
        reading["liturgyText"] = "Revisi operator\nAmin"
        await self.operator({"editRundown": {"id": doc["id"], "baseRevision": "2", "replace": doc}})
        doc["revision"] = "3"
        same(doc, saved(await self.request("GET", B+"plans")))
        template = {"id": "empty", "name": "Template", "segments": [], "revision": "0"}
        done = await pic("editTemplate", template, "0")
        template["revision"] = "1"
        same(template, done["draft"])
        same(template, next(t for t in (await self.request("GET", B+"plans"))["templates"] if t["id"] == "empty"))
        template["segments"].append({"id": "section", "name": "Bagian", "items": [{"id": "card", "placeholder": "Doa"}]})
        await self.operator({"editTemplate": {"id": "empty", "baseRevision": "1", "replace": template}})
        template["revision"] = "2"
        same(template, next(t for t in (await self.request("GET", B+"plans"))["templates"] if t["id"] == "empty"))
        creation = {"id": "child", "baseRevision": "0", "create": {
            "templateId": "empty", "name": "Sunday", "date": "2027-01-03", "startMinute": 0}}
        done = await self.request("POST", B+"plans", {"kind": "editRundown", "epoch": epoch, "edit": creation},
                                  headers={"Idempotency-Key": secrets.token_hex(16)})
        child = done["draft"]
        assert child["segments"][0]["items"][0]["level"] == "ITEM_LEVEL_TEMPLATE"
        same(child, next(t for t in (await self.operator())["rundowns"] if t["id"] == "child"))
        child["segments"][0]["items"].append({"id": "extra", "placeholder": "Closing", "durationSeconds": 0})
        done = await pic("editRundown", child, "1")
        same(done["draft"], next(t for t in (await self.operator())["rundowns"] if t["id"] == "child"))

        # Split a saved verse on the card. Its second page must render even if
        # the underlying library presentation only contained one slide.
        source = await self.request("GET", B+"library/{item}/preview", item=bible["id"])
        page = source["slides"][0]
        cut = page["verse"].index(" ")
        reading = doc["segments"][2]["items"][2]
        del reading["placeholder"]
        reading["presentation"] = {"presentationId": bible["id"], "name": bible["name"], "slideRange": {
            "verses": [{"firstSlideId": source["slideIds"][0], "sourceSlides": 1, "afterCharacters": [cut]}]}}
        await self.operator({"editRundown": {"id": doc["id"], "baseRevision": "3", "replace": doc}})
        doc["revision"] = "4"
        same(doc, saved(await self.request("GET", B+"plans")))
        doc["startMinute"] = 1439
        done = await pic("editRundown", doc, "4")
        doc["revision"] = "5"
        doc["segments"][0]["media"]["countdown"]["targetMinute"] = 1439
        same(doc, done["draft"])
        same(doc, saved(await self.operator()))
        picture = {"presentation": bible["id"], "revision": source["revision"], "screen": "qa",
                   "card": {"documentId": doc["id"], "itemId": reading["id"], "revision": doc["revision"]}}
        first = await self.request("POST", B+"preview-slide", picture | {"index": 0})
        second = await self.request("POST", B+"preview-slide", picture | {"index": 1})
        assert first != second
        # Imported liturgy is discoverable in myPlan while the operator keeps
        # the original library and can still edit its presentation.
        creed = {"id": "creed", "name": "Pengakuan Iman Rasuli", "library": "Others",
                 "groups": [{"id": "prayer", "slides": [{"id": "first", "enabled": True,
                            "elements": [{"text": {"text": "Aku percaya"}}]}]}]}
        await self.operator({"editPresentation": {"id": creed["id"], "baseRevision": "0",
                                                 "ops": [{"replace": creed}]}})
        catalogue = await self.request("GET", B+"plans")
        assert next(p for p in catalogue["presentations"] if p["id"] == "creed")["library"] == "Liturgi"
        prayer = doc["segments"][0]["items"][2]
        del prayer["placeholder"]
        prayer["presentation"] = {"name": creed["name"], "presentationId": creed["id"]}
        await pic("editRundown", doc, "5")
        doc["revision"] = "6"
        operator = await self.operator()
        same(doc, saved(operator))
        assert next(p for p in operator["presentations"] if p["id"] == "creed")["library"] == "Others"
        # Clearing the manuscript keeps the finished slides and the link.
        prayer.pop("liturgyText")
        await self.operator({"editRundown": {"id": doc["id"], "baseRevision": "6", "replace": doc}})
        doc["revision"] = "7"
        same(doc, saved(await self.request("GET", B+"plans")))
        same(doc, saved(await self.operator()))
        # The operator declines a request. The next one carries the signed-in PIC's own name.
        del doc["deleteRequestedBy"]
        await self.operator({"editRundown": {"id": doc["id"], "baseRevision": "7", "replace": doc}})
        doc["revision"] = "8"
        same(doc, saved(await self.request("GET", B+"plans")))
        await pic("editRundown", doc | {"deleteRequestedBy": "Somebody else"}, "8")
        doc |= {"revision": "9", "deleteRequestedBy": EXAMPLE["member"]}
        same(doc, saved(await self.operator()))
        # A PIC deletes only a rundown that the operator never changed.
        mistake = {"id": "mistake", "name": "Wrong date", "date": "2026-12-27", "segments": [], "revision": "0"}
        await pic("editRundown", mistake, "0")
        removable = (await self.request("GET", B+"plans"))["removable"]
        assert "mistake" in removable and doc["id"] not in removable
        await self.request("DELETE", B+"rundowns/{doc}", headers={"If-Match": '"1"'}, doc="mistake")
        for left in (await self.operator(), await self.request("GET", B+"plans")):
            assert "mistake" not in [r["id"] for r in left["rundowns"]]
            same(doc, saved(left))
        print("A PIC deleted an untouched rundown and asked for another at the real booth")
        await self.operator({"editRundown": {"id": doc["id"], "baseRevision": "9", "delete": {}}})
        await self.operator({"editPresentation": {"id": creed["id"], "baseRevision": "1", "ops": [{"delete": {}}]}})
        for snapshot in (await self.operator(), await self.request("GET", B+"plans")):
            assert all(r["id"] != doc["id"] for r in snapshot["rundowns"])
            assert all(p["id"] != creed["id"] for p in snapshot["presentations"])
        print("Verified operator → PIC → operator → PIC, including zeroes, layers, templates, instructions and deletions")

    async def exercise(self, real):
        post = lambda path, body=None, **kw: self.request("POST", path, body, **kw)
        get = lambda path: self.request("GET", path)
        sent = await post("/otp/{stage}", {"phone": EXAMPLE["phone"], "channel": "sms"}, stage="send")
        assert sent == {"sent": True, "channel": "sms"}
        signed_in = await post("/otp/{stage}", {"phone": EXAMPLE["phone"], "otp": EXAMPLE["otp"]})
        self.auth = NATIVE | {"Authorization": "Bearer "+signed_in["token"]}
        identity = await get("/me")
        self.auth["X-MyPlan-Account"] = identity["account"]
        await post("/guidelines", {"version": 1})
        prefs = "/me/notifications"
        assert not (await get(prefs))["enabled"]
        subscription = {"endpoint": "ExpoPushToken[local-fixture-only]", "language": "id"}
        assert (await self.request("PUT", prefs, subscription))["enabled"]
        assert not (await self.request("DELETE", prefs))["enabled"]
        await post("/reports", {"kind": "content", "subject": "Fixture", "details": "Check this example."})
        if real:
            for _ in range(40):
                try:
                    paired = await post("/booths", {"accessId": BOOTH, "passcode": EXAMPLE["passcode"]})
                    break
                except AssertionError as error:
                    if not any(f"HTTP {code}" in str(error) for code in (401, 404, 503)):
                        raise
                    await asyncio.sleep(0.3)
            else:
                raise AssertionError("No local booth connection")
        else:
            paired = await post("/booths", {"accessId": BOOTH, "passcode": EXAMPLE["passcode"]})
        assert paired[0]["id"] == BOOTH and paired[0]["online"]
        assert (await self.request("PATCH", "/booths/{id}", {"alias": "Balai"}))[0]["alias"] == "Balai"
        await get("/booths")
        latest = await get(B+"plans")
        assert latest["confirmed"] and latest["planProtocol"] == EXAMPLE["protocol"]
        # No remote imports are configured here. Every booth capability must
        # be present exactly once in the portable Web/iOS/Android scenario.
        expected = [*EXAMPLE["boothFeatures"], "editNewDraft"]
        assert sorted(expected) == sorted(latest["features"]), (expected, latest["features"])
        print("Paired with local booth. Protocol", latest["planProtocol"])
        stream = await self.client.get(PREFIX+B.format(id=BOOTH)+"events", headers=self.auth)
        assert stream.content_type == "text/event-stream"
        assert await stream.content.readuntil(b"\n\n") == b": Ready\n\n"
        events = SPEC["paths"][B+"events"]["get"]["x-sse-events"]

        async def frame(wanted):
            while True:
                block = await asyncio.wait_for(stream.content.readuntil(b"\n\n"), 10)
                assert block
                if not block.startswith(b"event: "):
                    continue
                name, raw = block.decode().strip().split("\n")
                name = name.removeprefix("event: ")
                check(events[name], json.loads(raw.removeprefix("data: ")))
                if name == wanted:
                    return json.loads(raw.removeprefix("data: "))

        async def save(draft):
            data = {"epoch": latest["epoch"], "kind": "editRundown", "edit": {
                "id": draft["id"], "baseRevision": draft["revision"], "replace": draft}}
            headers = {"Idempotency-Key": secrets.token_hex(16)}
            result = await post(B+"plans", data, headers=headers)
            assert (await post(B+"plans", data, headers=headers)) == result
            return result

        if not latest["rundowns"]:
            await save(EXAMPLE["rundown"] | {"revision": "0"})
            latest = await get(B+"plans")
        base = latest["rundowns"][0]
        first, second = copy.deepcopy(base), copy.deepcopy(base)
        first["segments"][1]["items"][1]["placeholder"] = EXAMPLE["newTitle"]
        second["segments"][1]["items"][1]["operatorNote"] = "Stand by"
        await save(first)
        await frame("booth")
        result = await post(B+"plans/compare", {"kind": "editRundown", "base": base, "draft": second})
        assert not result["conflicts"]
        card = result["draft"]["segments"][1]["items"][1]
        assert card["operatorNote"] == "Stand by" and card["placeholder"] == EXAMPLE["newTitle"]
        await save(result["draft"])
        latest = await get(B+"plans")
        document = latest["rundowns"][0]
        link = await post(C+"speaker")
        assert link == await post(C+"speaker")
        await post(D+"check-files", {"revision": document["revision"]})
        data = pdf(b"myPlan")
        digest = hashlib.sha256(data).hexdigest()
        await post(U, {"name": EXAMPLE["file"], "upload": self.params["upload"], "bytes": len(data), "sha256": digest})
        await self.request("PATCH", U+"/{upload}", binary=data,
                           headers={"Upload-Offset": "0", "X-Chunk-SHA256": digest})
        assert (await get(U+"/{upload}"))["offset"] == len(data)
        receipt = await post(U+"/{upload}/complete")
        assert receipt == await post(U+"/{upload}/complete")
        for _ in range(60):
            attachments = await get(B+"attachments")
            if attachments[0].get("arrived"):
                break
            await asyncio.sleep(0.2)
        else:
            raise AssertionError("No booth receipt for the tested attachment")
        attachment, = attachments
        assert attachment["digest"] == digest and attachment["version"] == receipt["attachment"]["version"]
        print("One verified PDF delivered to the booth")
        bibles = await get(B+"bibles")
        assert bibles, "the booth has no Bible"
        if real:
            material = await post(B+"materials", {"kind": "editRundown", "action": "attach", "doc": document["id"],
                "item": self.params["item"], "epoch": latest["epoch"], "revision": document["revision"],
                "files": [{"id": attachment["id"], "version": attachment["version"]}]})
            item = material["document"]["segments"][1]["items"][1]
            slides = await self.request("GET", B+"library/{item}/preview", item=item["presentation"]["presentationId"])
            assert len(slides["slides"]) == 1
            params = {"bible": bibles[0]["abbreviation"], "query": "Yohanes 3:16", "slideParts": 0, "verseNumbers": True}
            passage = await post(B+"scripture", params)
            assert passage["slides"] and passage["preparation"]
            bible = await post(B+"scripture", params | {"save": True, "preparation": passage["preparation"]})
            print("Imported PDF and saved a signed passage in the disposable core")
        await post(D+"rehearse")
        latest = await get(B+"plans")
        guest = next(s for s in latest["speakers"] if s["code"] == link["code"])
        assert f'{latest["speakerOrigin"]}/{guest["code"]}' == link["url"]
        await self.request("DELETE", C+"speaker", headers={"If-Match": link["code"]})
        if not real:
            async def booth_change(**values):
                async with self.client.post("/fixture", json=values) as response:
                    assert response.status == 200
            visit = dict(document=document["id"], revision=str(document["revision"]), run=1, second=32410,
                         segment="opening", item="welcome", elapsed=10, skipped=[], estimate=120,
                         stage=30, running=True)
            await booth_change(live=document["id"], visit=visit)
            assert await frame("service") == visit
            await booth_change(visit={})
            assert (await frame("service"))["stale"]
            await booth_change(live="")
            assert await frame("service") == {}
            activity = {"download": {"id": attachment["id"], "version": attachment["version"], "transferred": 0},
                        "upload": {"name": "slide.pdf", "bytes": 1024, "transferred": 128}}
            await booth_change(activity=activity)
            assert await frame("transfers") == activity
            await booth_change(activity={})
            assert await frame("transfers") == {}
            print("Verified Live, stale, transfer and cleared SSE frames")
        else:
            await self.round_trip(latest["epoch"], bible)
        await self.request("DELETE", "/me")
        await frame("expired")
        stream.close()
        self.auth = NATIVE
        admin = await post("/admin/session", {"email": "admin@example.test", "password": "test"})
        self.auth = NATIVE | {"Authorization": "Bearer "+admin["token"]}
        await get("/admin/session")
        report, = await get("/admin/reports")
        await post("/admin/reports/{report}", {"outcome": "dismissed"}, report=report["id"])
        await get("/admin/recovery")
        await self.request("DELETE", "/admin/session")
        print(self.calls, "verified HTTP exchanges plus booth and expired SSE frames")


async def main(args):
    validate(SPEC)
    args.operator_port = None
    args.pair = True
    args.extra = 0
    with tempfile.TemporaryDirectory() as folder, socket.socket() as http:
        http.bind(("127.0.0.1", args.port))
        http.listen()
        args.port = http.getsockname()[1]
        app = site(Path(folder), args)
        routes = {(r.resource.canonical.removeprefix(PREFIX), r.method.lower()) for r in app.router.routes()
                  if r.resource.canonical.startswith(PREFIX) and r.method != "HEAD"}
        declared = {(path, op) for path, operations in SPEC["paths"].items() for op in operations if op != "parameters"}
        assert routes == declared, routes ^ declared
        print("OpenAPI 3.1 matches all", len(routes), "gateway routes")
        runner = web.AppRunner(app, access_log=None, shutdown_timeout=1)
        await runner.setup()
        try:
            await web.SockSite(runner, http).start()
            async with ClientSession(f"http://127.0.0.1:{args.port}", cookie_jar=DummyCookieJar()) as client:
                await Traffic(client, args.operator_port).exercise(bool(args.core))
        finally:
            await runner.cleanup()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=18751)
    parser.add_argument("--core", type=Path)
    asyncio.run(main(parser.parse_args()))
