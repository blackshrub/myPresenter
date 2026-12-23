"""Loopback-only myPlan test site. No production keys, OTP, storage or outputs."""
import argparse
import asyncio
import copy
import json
import os
from pathlib import Path
import secrets
import sys
import socket
import tempfile
import time

from aiohttp import web

APP = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(APP.parents[1] / "gateway"))
from access import Gateway
from plan_conflicts import CARD_KINDS
from myplan import MyPlan

EXAMPLE = json.loads((APP / "tests/service.json").read_text())
BOOTH = EXAMPLE["accessId"]


async def directory(method, path, **options):
    person = {"id": "pic", "church_id": "test", "full_name": EXAMPLE["member"],
              "is_active": True, "phone": EXAMPLE["phone"]}
    if path == "/member-auth/send-otp":
        return {"success": True, "channel_used": options["data"]["channel"]}
    if path == "/member-auth/verify-otp":
        if options["data"]["otp_code"] != EXAMPLE["otp"]:
            raise web.HTTPForbidden()
        if options["data"]["phone"].endswith("81299998877"):
            person.update(id="pic2", full_name="PIC 2")
        return {"access_token": "local", "member": person}
    if path == "/auth/login" and options["data"]["email"] == "admin@example.test":
        return {"access_token": "x" * 40}
    if options.get("token") == "Bearer " + "x" * 40:
        return {"/auth/me": {"id": "a", "role": "super_admin", "is_active": True},
                "/members/": [person], "/members/pic": person}[path]
    raise web.HTTPForbidden()


def song(ident="song", title="Nyanyian harapan", text="Harapan baru", chorus="Bersama kembali"):
    return {"id": ident, "name": title, "library": "Song", "groups": [
        {"id": key, "name": label, "slides": [{"id": key, "enabled": True, "elements": [{"text": {"text": words}}]}]}
        for key, label, words in [("v", "Verse", text), ("c", "Chorus", chorus)] if words]}


class TestBooth:
    closed = False

    def __init__(self, plan, count):
        self.plan = plan
        gateway = self.gateway = plan.gateway
        self.songs = {"song": song()}
        self.hold = False
        self.epoch = "local-test"
        self.writes = 0
        self.offers = []
        self.media = []
        document = copy.deepcopy(EXAMPLE["rundown"])
        if count:
            document["segments"][-1]["items"].extend(
                {"id": f"item-{i}", "placeholder": f"Item {i}", "libraryCategory": "Liturgi"}
                for i in range(count))
        self.snapshot = {"planProtocol": EXAMPLE["protocol"], "planCategories": True, "rundowns": [document],
                         "templates": [{"id": "template", "name": "Minggu pagi", "revision": "1",
                                        "segments": copy.deepcopy(document["segments"])}],
                         "presentations": [{"id": "song", "name": self.songs["song"]["name"], "library": "Song", "revision": "1"}]}
        with gateway.db:
            gateway.db.execute("INSERT INTO booths VALUES (?,?,?,?,1,?)", (
                BOOTH, "test", gateway.digest("code", BOOTH, EXAMPLE["passcode"]), EXAMPLE["booth"], int(time.time())))
            gateway.store_code(BOOTH, "A2BC34", gateway.digest("code", BOOTH, "0042"))
        gateway.plan_call = self.exchange
        gateway.controls[BOOTH] = self
        gateway.plan_file_booths.add(BOOTH)
        gateway.plan_features[BOOTH] = set(EXAMPLE["boothFeatures"])

    async def exchange(self, booth, client, action, *, expected_epoch, limit):
        if booth not in self.gateway.controls:
            raise web.HTTPServiceUnavailable()
        epoch = self.epoch
        if expected_epoch is not None and expected_epoch != epoch:
            raise web.HTTPConflict()
        snap = copy.deepcopy(self.snapshot)
        if not action:
            return snap, epoch
        if action is self.plan.library:
            async def read_song(ident, _):
                return {"presentation": self.songs[ident], "revision": "1"}
            return await self.plan.library.read(booth, self, snap, epoch, read_song)
        body = action(snap) if callable(action) else action
        kind, edit = next(iter(body.items()))
        if kind in ("editRundown", "editTemplate"):
            docs = self.snapshot["rundowns" if kind == "editRundown" else "templates"]
            self.writes += 1
            if "delete" in edit:
                docs[:] = [doc for doc in docs if doc["id"] != edit["id"]]
                self.gateway.plans_changed(booth)
                return {"done": {"id": edit["id"], "revision": str(int(edit["baseRevision"]) + 1)}}, epoch
            new = copy.deepcopy(edit["replace"])
            new["revision"] = str(int(edit["baseRevision"]) + 1)
            docs[:] = [doc for doc in docs if doc["id"] != new["id"]] + [new]
            self.gateway.plans_changed(booth)
            return {"done": {"id": new["id"], "revision": new["revision"]}}, epoch
        if kind == "importPlanAttachment":
            # The common journey uses a single-page PDF. The Web gate also
            # imports the exact bytes into a real, disposable Rust library.
            file = next((row for row in self.plan.assets.shelf(booth)
                         if row["id"] == edit.get("attachmentId") and row["version"] == edit.get("version")
                         and row["arrived"] and row["mime"] == "application/pdf"), None)
            if not file:
                raise web.HTTPConflict()
            ident = f'plan-deck-{file["id"]}-{file["version"]}'
            info = {"id": ident, "library": "PPT", "name": file["name"].rsplit(".", 1)[0], "revision": "1"}
            if ident not in self.songs:
                self.snapshot["presentations"].append(info)
            self.songs[ident] = info | {"groups": [{"id": "pdf", "slides": [{"id": "one", "enabled": True}]}]}
            return {"deckImported": {"presentationId": ident, "revision": "1", "slides": 1}}, epoch
        if kind == "listMedia":
            return {"mediaShelf": {"assets": self.media}}, epoch
        if kind == "importDeck":
            result = {"presentationId": "canva-imported", "canvaPages": 3, "canvaClips": 1, "revision": "1",
                      "deck": {"file": "Khotbah dari Canva"}}
            if not any(p["id"] == result["presentationId"] for p in self.snapshot["presentations"]):
                self.snapshot["presentations"].append({"id": result["presentationId"], "library": "PPT",
                                                         "name": result["deck"]["file"], "revision": "1"})
            return {"deckImported": result}, epoch
        if kind == "checkRundownFiles":
            doc = next(doc for doc in snap["rundowns"] if doc["id"] == edit["playlistId"])
            return {"playlistCheck": {"playlistId": doc["id"], "revision": doc["revision"]}}, epoch
        if kind == "searchLibrary":
            return {"libraryHits": {"hits": list(snap["presentations"])}}, epoch
        if kind == "getPresentation":
            if edit["id"] not in self.songs:
                return {"error": {"code": "ERROR_CODE_NOT_FOUND"}}, epoch
            return {"presentation": {"presentation": self.songs[edit["id"]], "revision": "1"}}, epoch
        if kind in ("proposeSong", "fitSavedLyrics"):
            proposed = edit.get("draft")
            if not proposed:
                verse, _, chorus = edit["text"].partition("\n[Chorus]\n")
                proposed = song("new-song", edit["name"] or verse.splitlines()[0], verse, chorus)
            return {"songProposal": {"presentation": proposed, "review": {"status": 1}}}, epoch
        if kind == "checkLyrics":
            return {"lyricReview": {"status": 1}}, epoch
        if kind == "editPresentation":
            result = edit["ops"][0]["replace"]
            self.songs[edit["id"]] = result
            self.snapshot["presentations"] = [dict(id=k, name=s["name"], library=s["library"], revision="1")
                                               for k, s in self.songs.items()]
            self.gateway.plans_changed(booth)
            return {"done": {"id": edit["id"], "revision": "2"}}, epoch
        if kind == "listBibles":
            return {"bibles": {"bibles": [{"abbreviation": "TB", "name": "Terjemahan Baru", "books": 66},
                                          {"abbreviation": "BIS", "name": "Bahasa Indonesia Sehari-hari", "books": 66}]}}, epoch
        raise web.HTTPNotImplemented(text=kind)

    async def send_json(self, message):
        if message["event"] == "plan_file":
            self.offers.append(message["transfer"])
            if not self.hold:
                asyncio.get_running_loop().call_later(0.5, self.receive)

    def receive(self):
        while self.offers:
            offer = self.offers.pop(0)
            if self.gateway.db.execute("SELECT 1 FROM plan_assets WHERE id=? AND blob=?",
                                       (offer["id"], offer["version"])).fetchone():
                with self.gateway.db:
                    self.gateway.db.execute("INSERT OR REPLACE INTO plan_asset_receipts VALUES (?,?,?)",
                                            (offer["id"], offer["version"], int(time.time())))
        self.gateway.plan_assets.inflight.pop(BOOTH, None)
        self.gateway.plans_changed(BOOTH)

    async def change(self, request):
        update = await request.json()
        if update.get("desktopLyrics"):
            desktop = json.loads((APP.parents[1] / "contracts/myplan/lyrics.json").read_text())
            self.songs[desktop["id"]] = desktop
            self.snapshot["presentations"][0]["library"] = desktop["library"]
        if "baseline" in update:
            self.plan.web_root = APP / ("dist/baseline" if update["baseline"] else "dist/web")
        if "online" in update:
            if not update["online"] and update.get("waitForSongs") and BOOTH in self.plan.library.jobs:
                await asyncio.wait_for(asyncio.shield(self.plan.library.jobs[BOOTH]), 5)
            if update["online"]:
                self.gateway.controls[BOOTH] = self
                await self.plan.assets.kick(BOOTH, self)
            else:
                self.gateway.controls.pop(BOOTH, None)
        if "media" in update:
            self.media = [{"name": name, "path": f"/private/{name}.png"} for name in update["media"]]
            self.plan.library.remember_media(BOOTH, {"mediaShelf": {"assets": self.media}})
        if "activity" in update:
            self.plan.file_sync.activity[BOOTH] = update["activity"]
        if "hold" in update:
            self.hold = update["hold"]
            if not self.hold:
                self.receive()
        if "live" in update:
            self.gateway.remote.speakers.set_live(BOOTH, update["live"])
        if "visit" in update:
            self.gateway.remote.speakers.service(BOOTH, update["visit"])
        if update.get("disconnect"):
            device, = self.plan.devices(BOOTH)
            self.plan.disconnect(BOOTH, device["id"])
        if update.get("reviewRules"):
            with self.gateway.db:
                self.gateway.db.execute("DELETE FROM plan_guidelines WHERE member='pic'")
        if update.get("secondPic"):
            with self.gateway.db:
                self.gateway.db.execute("INSERT INTO plan_access VALUES ('test','pic2')")
                self.gateway.db.execute("INSERT INTO plan_guidelines VALUES ('test','pic2',1,1)")
                self.gateway.db.execute("INSERT INTO pairings(account,booth) VALUES ('test:pic2',?)", (BOOTH,))
        if "access" in update:
            with self.gateway.db:
                if update["access"]:
                    self.gateway.db.execute("INSERT OR IGNORE INTO plan_access VALUES ('test','pic')")
                else:
                    self.gateway.db.execute("DELETE FROM plan_access WHERE member='pic'")
        doc = next(d for d in self.snapshot["rundowns"] if d["id"] == EXAMPLE["document"])
        if any(key in update for key in ("patch", "section", "details", "restart")):
            if "patch" in update:
                card = next(i for s in doc["segments"] for i in s.get("items", []) if i["id"] == EXAMPLE["item"])
                # A protobuf oneof replaces the previous card kind atomically.
                if CARD_KINDS.intersection(update["patch"]):
                    for key in CARD_KINDS:
                        card.pop(key, None)
                card.update(update["patch"])
            if "section" in update:
                doc["segments"][1].update(update["section"])
            if "details" in update:
                doc.update(update["details"])
            if update.get("restart"):
                self.epoch = secrets.token_hex(16)
                doc["revision"] = "1"
            else:
                doc["revision"] = str(int(doc["revision"]) + 1)
        if update.keys() - {"visit", "activity"}:
            self.gateway.plans_changed(BOOTH)
        return web.json_response({"writes": self.writes, "document": doc})


def site(root, args):
    for key in list(os.environ):
        if key.startswith(("MP_PLAN_", "MP_BACKUP_", "MP_ACCESS_", "MP_GOOGLE_DRIVE_")):
            del os.environ[key]
    origin = f"http://127.0.0.1:{args.port}"
    if args.core and (args.core.parent / "pptx_check").is_file():
        os.environ["MP_PLAN_PPTX_WORKER"] = str(args.core.parent / "pptx_check")
    gateway = Gateway(root / "test.sqlite", secrets.token_hex(32), secrets.token_hex(32), origin,
                      lyrics_core=getattr(args, "preparation_worker", None))
    public = "http://127.0.0.1:18745" if getattr(args, "device_forward", False) else origin
    plan = MyPlan(gateway, public, origin + "/no-upstream", "test")
    plan.faith = directory
    with gateway.db:
        gateway.db.execute("INSERT INTO plan_access VALUES ('test','pic')")
        gateway.db.execute("INSERT INTO plan_guidelines VALUES ('test','pic',1,1)")
    if link := getattr(args, "web_link", None):
        plan.web_root = link.absolute()
        plan.active_root()
    app = gateway.app(plan=plan)
    if getattr(args, "check_contract", False):
        from wire_contract import check_http
        app.middlewares.append(check_http)
    if getattr(args, "updates", None):
        from updates import install
        install(app, args.updates)
    if args.core:
        (root / "settings.json").write_text(json.dumps({
            "screens": [{"id": "qa", "name": "Preview", "output": "none", "width": 640, "height": 360,
                         "fps": 30.0, "stage": False, "premultiplied_alpha": False, "alpha": False}],
            "update": {"source": str(root / "updates")},
        }))
        (root / "settings.access.json").write_text(json.dumps({
            "enabled": True, "name": EXAMPLE["booth"], "access_id": BOOTH,
            "passcode": EXAMPLE["passcode"], "token": secrets.token_urlsafe(40)}))

        async def core(_):
            env = {"HOME": str(root), "PATH": os.environ["PATH"], "TMPDIR": str(root),
                   "LD_LIBRARY_PATH": os.getenv("LD_LIBRARY_PATH", ""), "MP_ACCESS_GATEWAY": origin,
                   "MP_ACCESS_ENROLLMENT": gateway.enrollment, "XDG_RUNTIME_DIR": str(root),
                   "MYPRESENTER_NO_HW_VIDEO": "1", "LP_NUM_THREADS": "4", "RAYON_NUM_THREADS": "4",
                   "WGPU_BACKEND": os.getenv("WGPU_BACKEND", "gl"), "LIBGL_ALWAYS_SOFTWARE": "true",
                   "EGL_PLATFORM": "surfaceless"}
            if "VK_DRIVER_FILES" in os.environ:
                env["VK_DRIVER_FILES"] = os.environ["VK_DRIVER_FILES"]
            proc = await asyncio.create_subprocess_exec(
                args.core, "--store", str(root / "library.db"), "--settings", str(root / "settings.json"),
                "--api", "127.0.0.1:0", "--audio-device", "none", "--advance", "0", "--seconds", "0",
                "--rate", "30", "--bibles", str(APP.parents[1] / "data/bibles"), cwd=root, env=env,
                stdout=asyncio.subprocess.PIPE if hasattr(args, "operator_port") else None)
            try:
                if proc.stdout is not None:
                    # Use the port actually bound by this process. Reserving a port
                    # and releasing it before spawning races concurrent test servers.
                    async with asyncio.timeout(45):
                        async for line in proc.stdout:
                            if line.startswith(b"api: ws://127.0.0.1:"):
                                args.operator_port = int(line.rsplit(b":", 1)[1].split(b"/")[0])
                                break
                        else:
                            raise RuntimeError("Disposable booth did not bind its operator API")
                yield
            finally:
                if proc.returncode is None:
                    proc.terminate()
                await proc.communicate()
        app.cleanup_ctx.append(core)
    else:
        booth = TestBooth(plan, args.extra)
        app.router.add_post("/fixture", booth.change)
        if not args.pair:
            with gateway.db:
                gateway.db.execute("INSERT INTO pairings(account,booth) VALUES ('test:pic',?)", (BOOTH,))
    if getattr(args, "sources", False):
        import plan_drive
        from evidence import observe
        observe(app, EXAMPLE)
        plan.assets.drive.key = "loopback"
        plan_drive.API = origin + "/fixture/drive/"

        async def google(request):
            ident = request.match_info["file"]
            pdf = (APP / "tests/renungan.pdf").read_bytes().replace(b"(myPlan)", b"(Drive!)")
            if request.query.get("alt") == "media":
                return web.Response(body=pdf)
            return web.json_response({"id": ident, "name": EXAMPLE["driveFile"], "version": "42",
                                      "size": str(len(pdf)), "mimeType": "application/pdf",
                                      "capabilities": {"canDownload": ident != "private-file"}})

        app.router.add_get("/fixture/drive/{file}", google)
    return app


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--web-link", type=Path, help="Stable symlink for the local promotion and rollback rehearsal")
    parser.add_argument("--port", type=int, default=18745)
    parser.add_argument("--check-contract", action="store_true")
    parser.add_argument("--core", type=Path)
    parser.add_argument("--preparation-worker", help="Local read-only worker WebSocket for song analysis and offline Bible tests")
    parser.add_argument("--updates", type=Path, help="Local test-only Expo export directory")
    parser.add_argument("--extra", type=int, default=0)
    parser.add_argument("--pair", action="store_true")
    parser.add_argument("--sources", action="store_true", help="Local Drive source for all targets and Canva fixture for TestBooth")
    parser.add_argument("--device-forward", action="store_true", help="App connects from loopback port 18745 via adb reverse")
    opts = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder, socket.socket() as listener:
        listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        listener.bind(("127.0.0.1", opts.port))
        # Claim this port before another disposable worker asks for one.
        listener.listen()
        opts.port = listener.getsockname()[1]
        print(f"Loopback {opts.port}", flush=True)
        web.run_app(site(Path(folder), opts), sock=listener, access_log=None, shutdown_timeout=2)
