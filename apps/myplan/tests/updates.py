"""Expo Updates v1 fixture. Only mounted on the disposable loopback site."""
import base64
from datetime import datetime, timezone
import hashlib
import json
import mimetypes
from pathlib import Path
import re
import uuid

from aiohttp import web

PORT = json.loads(Path(__file__).with_name("service.json").read_text())["updatesPort"]
ORIGIN = f"http://127.0.0.1:{PORT}"
PATH = "/__updates"
HEADERS = {"expo-protocol-version": "1", "expo-sfv-version": "0", "Cache-Control": "no-store"}


def install(app, directory):
    directory = directory.resolve()
    meta = json.loads((directory / "metadata.json").read_bytes())["fileMetadata"]
    config = json.loads((directory / "config.json").read_bytes())
    if (config.get("scheme") != "myplan-test" or config["extra"]["origin"] != ORIGIN or
            config["updates"]["url"] != ORIGIN + PATH):
        raise ValueError("Use the myPlan local test export only")
    runtimes = json.loads((directory / "runtime.json").read_bytes())
    assets = {}
    states = {}

    def asset(name, ext):
        path = (directory / name).resolve()
        if not path.is_relative_to(directory):
            raise ValueError(name)
        digest = hashlib.sha256(path.read_bytes()).digest()
        # expo-asset resolves a static image by Metro's fileHashes entry,
        # exported as assets/<key>. Keep SHA-256 for byte integrity in hash.
        key = digest.hex() if ext == "hbc" else path.name
        if not re.fullmatch(r"[a-f0-9]{32,64}", key):
            raise ValueError(f"Unexpected asset key for {name}")
        kind = mimetypes.guess_type("file." + ext)[0] or "application/octet-stream"
        if ext == "hbc":
            kind = "application/javascript"
        assets[key] = (path, kind)
        return dict(key=key, hash=base64.urlsafe_b64encode(digest).decode().rstrip("="),
                    fileExtension="." + ext, contentType=kind, url=ORIGIN + PATH + "/assets/" + key)

    for target in ("ios", "android"):
        bundle = meta[target]
        control = directory / f"baseline-{target}.hbc"
        states[target] = dict(mode="hold", requests=[], downloads=0,
                              baseline=asset(control.name, "hbc") if control.is_file() else None,
                              launch=asset(bundle["bundle"], "hbc"),
                              assets=[asset(a["path"], a["ext"]) for a in bundle["assets"]])

    def launch(state):
        return state["baseline"] if state["mode"] == "baseline" else state["launch"]

    async def download(request):
        key = request.match_info["key"]
        if key not in assets:
            raise web.HTTPNotFound()
        path, kind = assets[key]
        for state in states.values():
            if launch(state)["key"] == key:
                state["downloads"] += 1
        return web.FileResponse(path, headers={"Content-Type": kind})

    async def control(request):
        state = states.get(request.match_info["platform"])
        if state is None:
            raise web.HTTPNotFound()
        if request.method == "POST":
            mode = request.match_info["mode"]
            if mode not in {"hold", "offer", "rollback"} and not (mode == "baseline" and state["baseline"]):
                raise web.HTTPBadRequest()
            if mode in {"offer", "baseline"}:
                state["id"] = str(uuid.uuid4())
            state.update(mode=mode, at=datetime.now(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00","Z"),
                         requests=[], downloads=0)
        result = {k: v for k, v in state.items() if k not in ("launch", "assets", "baseline")}
        return web.json_response({**result, "hasBaseline": bool(state["baseline"])})

    async def manifest(request):
        headers = request.headers
        state = states.get(headers.get("expo-platform"))
        runtime = headers.get("expo-runtime-version", "")
        if (state is None or headers.get("expo-channel-name") != "myplan-local" or
                not re.fullmatch(r"[a-f0-9]{40}", runtime) or
                runtimes.get(headers.get("expo-platform")) != runtime):
            raise web.HTTPBadRequest()
        current = headers.get("expo-current-update-id")
        state["requests"].append(dict(current=current, embedded=headers.get("expo-embedded-update-id"),
                                      runtime=runtime))
        if state["mode"] in {"offer", "baseline"} and current != state["id"]:
            payload = dict(id=state["id"], createdAt=state["at"], runtimeVersion=runtime,
                           launchAsset=launch(state), assets=state["assets"],
                           metadata={}, extra={"expoClient": config})
            return web.json_response(payload, headers=HEADERS, content_type="application/expo+json")
        if state["mode"] == "rollback":
            directive = {"type": "rollBackToEmbedded", "parameters": {"commitTime": state["at"]}}
            body = ('--myplan\r\nContent-Disposition: form-data; name="directive"\r\n'
                    'Content-Type: application/json\r\n\r\n' + json.dumps(directive) + '\r\n--myplan--\r\n')
            return web.Response(body=body.encode(), headers={
                **HEADERS, "Content-Type": "multipart/mixed; boundary=myplan"})
        return web.Response(status=204, headers=HEADERS)

    app.router.add_get(PATH, manifest)
    app.router.add_get(PATH + "/assets/{key}", download)
    app.router.add_get(PATH + "/{platform}", control)
    app.router.add_post(PATH + "/{platform}/{mode}", control)
