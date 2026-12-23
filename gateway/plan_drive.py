"""Read one public Drive file. No browser tokens, folder access or arbitrary URL fetches."""
import asyncio
from contextlib import asynccontextmanager
from dataclasses import dataclass
import os
from pathlib import Path
import re
import unicodedata
from urllib.parse import parse_qs, urlsplit

from aiohttp import ClientError, ClientTimeout, web
from access import object_body

API = "https://www.googleapis.com/drive/v3/files/"
SLIDES = "application/vnd.google-apps.presentation"
ID = re.compile(r"[a-zA-Z0-9_-]{10,160}\Z")
LINK = "Paste a Google Drive file link. Open the file first if you have a folder link."
PRIVATE = "Open Share in Google Drive. Select Anyone with the link and Viewer. Allow downloads, then try again."
UNAVAILABLE = "Google Drive is unavailable. Check the connection and try again."
CONFIG = "Google Drive is not configured. Ask your administrator to check the Drive API key."
CHANGED = "The Drive file changed. Check the link again before importing."


def parse_link(link):
    if not isinstance(link, str) or len(link) > 2048 or re.search(r"[\s\\\x00-\x1f]", link):
        raise web.HTTPBadRequest(text=LINK)
    try:
        url = urlsplit(link)
        params = parse_qs(url.query, keep_blank_values=True, max_num_fields=40)
    except ValueError:
        raise web.HTTPBadRequest(text=LINK) from None
    file = ""
    if url.scheme == "https" and url.netloc.lower() == "drive.google.com":
        match = re.fullmatch(r"/file/(?:u/\d+/)?d/([^/]+)(?:/(?:view|edit|preview))?/?", url.path)
        if match:
            file = match[1]
        elif url.path in ("/open", "/uc") and len(params.get("id", [])) == 1:
            file = params["id"][0]
    if url.scheme == "https" and url.netloc.lower() == "docs.google.com":
        match = re.fullmatch(r"/presentation/(?:u/\d+/)?d/([^/]+)(?:/(?:edit|view|preview|present))?/?", url.path)
        if match:
            file = match[1]
    keys = params.get("resourcekey", [])
    if not ID.fullmatch(file) or keys and (len(keys) != 1 or not re.fullmatch(r"[-\w]{1,200}", keys[0], re.ASCII)):
        raise web.HTTPBadRequest(text=LINK)
    return file, keys[0] if keys else ""


@dataclass(frozen=True)
class File:
    id: str
    key: str
    version: str
    name: str
    ext: str
    size: int
    export: bool

    def info(self):
        return {"name": self.name, "bytes": self.size, "version": self.version, "export": self.export}


class Drive:
    def __init__(self, assets):
        self.assets = assets
        secret_file = os.environ.get("MP_GOOGLE_DRIVE_API_KEY_FILE")
        try:
            self.key = (Path(secret_file).read_text() if secret_file else os.environ.get("MP_GOOGLE_DRIVE_API_KEY", "")).strip()
        except (OSError, UnicodeError):
            self.key = ""  # A missing Drive secret must not interrupt the rest of the service.
        self.sessions = asyncio.Semaphore(5)

    @property
    def enabled(self):
        return bool(self.key and (self.assets.scanner or not self.assets.require_scan))

    @asynccontextmanager
    async def google(self, ident, resource, *, export=False, metadata=False):
        if not self.enabled:
            raise web.HTTPServiceUnavailable(text=CONFIG)
        # Never forward the API key or resource key through a redirect.
        headers = {"X-Goog-Api-Key": self.key, "Accept-Encoding": "identity"}
        if resource:
            headers["X-Goog-Drive-Resource-Keys"] = f"{ident}/{resource}"
        if metadata:
            params = {"supportsAllDrives": "true", "fields": "id,name,mimeType,version,size,trashed,capabilities(canDownload)"}
        elif export:
            params = {"mimeType": "application/pdf"}
        else:
            params = {"supportsAllDrives": "true", "alt": "media"}
        timeout = ClientTimeout(total=15 if metadata else 480, connect=8, sock_read=35)
        if self.sessions.locked():
            raise web.HTTPTooManyRequests(text="Other files are being prepared. Try again shortly.")
        async with self.sessions:
            try:
                url = API + ident + ("/export" if export else "")
                async with self.assets.plan.http.get(url, headers=headers, params=params, timeout=timeout,
                                                     auto_decompress=False, allow_redirects=False) as response:
                    if response.status == 429:
                        raise web.HTTPTooManyRequests(text="Drive is busy. Try again in a few minutes.")
                    if response.status != 200:
                        if response.status in (400, 401, 403, 404):
                            reason = (await response.content.read(8192)).lower()
                            if any(marker in reason for marker in (b"api_key", b"accessnotconfigured", b"service_disabled", b"api key")):
                                raise web.HTTPServiceUnavailable(text=CONFIG)
                            if b"ratelimit" in reason or b"quota" in reason:
                                raise web.HTTPTooManyRequests(text="Drive reached its download limit. Try again later.")
                            if export:
                                raise web.HTTPUnprocessableEntity(text="Drive could not export the slides. Share a PDF or PPTX file.")
                            raise web.HTTPForbidden(text=PRIVATE)
                        raise web.HTTPBadGateway(text=UNAVAILABLE)
                    yield response
            except (ClientError, TimeoutError) as error:
                raise web.HTTPBadGateway(text=UNAVAILABLE) from error

    async def metadata(self, ident, resource):
        async with self.google(ident, resource, metadata=True) as response:
            try:
                meta = await response.json()
            except ValueError:
                raise web.HTTPBadGateway(text=UNAVAILABLE) from None
        if not isinstance(meta, dict) or not isinstance(meta.get("capabilities"), dict) or not isinstance(meta.get("name"), str):
            raise web.HTTPBadGateway(text=UNAVAILABLE)
        if meta.get("id") != ident or meta.get("trashed"):
            raise web.HTTPForbidden(text=PRIVATE)
        return meta

    async def inspect(self, link, version=None):
        from plan_assets import LIMITS, checked_name
        ident, resource = parse_link(link)
        meta = await self.metadata(ident, resource)
        mime = meta.get("mimeType")
        if mime == "application/vnd.google-apps.folder":
            raise web.HTTPBadRequest(text=LINK)
        if meta.get("capabilities", {}).get("canDownload") is not True:
            raise web.HTTPForbidden(text=PRIVATE)
        export = mime == SLIDES
        name = unicodedata.normalize("NFC", meta.get("name", "")).strip()
        if export:
            name = re.sub(r'[/\\:*?<>|"]', "-", name) + ".pdf"
        name, extension = checked_name(name)
        expected, maximum = LIMITS[extension]
        if not export and mime not in (expected, "application/octet-stream"):
            raise web.HTTPUnsupportedMediaType(text="The Drive file type does not match the filename.")
        raw = str(meta.get("size", 0))
        size = int(raw) if not export and re.fullmatch("[0-9]{1,20}", raw) else 0
        if not export and not 0 < size <= maximum:
            raise web.HTTPUnprocessableEntity(text=f"Choose a non-empty file up to {maximum // 1048576} MB.")
        stamp = str(meta.get("version", ""))
        if not stamp.isdigit() or version is not None and stamp != version:
            raise web.HTTPConflict(text=CHANGED)
        return File(ident, resource, stamp, name, extension, size, export)

    async def download(self, file, stage, maximum):
        if file.size > maximum:
            raise web.HTTPUnprocessableEntity(text="This file exceeds the available space.")
        async with self.google(file.id, file.key, export=file.export) as response:
            size, digest = await self.assets.write(response, stage, file.ext, maximum)
        if file.size and size != file.size:
            raise web.HTTPConflict(text=CHANGED)
        # Recheck version, download permission and identity after the transfer.
        current = await self.metadata(file.id, file.key)
        if str(current.get("version", "")) != file.version or current["capabilities"].get("canDownload") is not True:
            raise web.HTTPConflict(text=CHANGED)
        return size, digest

    async def preview(self, request):
        plan = self.assets.plan
        account = plan.account(plan.identity(request))
        plan.paired(request.match_info["id"], account)
        plan.gateway.spend(f"drive:{account}", 60, 600)
        file = await self.inspect((await object_body(request)).get("link"))
        return web.json_response(file.info(), headers={"Cache-Control": "no-store"})

    async def attach(self, request):
        account, _, _ = self.assets.identity(request)
        self.assets.gateway.spend(f"drive:{account}", 60, 600)
        body = await object_body(request)
        if not isinstance(body.get("version"), str):
            raise web.HTTPBadRequest(text=LINK)
        file = await self.inspect(body.get("link"), body["version"])
        return await self.assets.save_upload(request, self.assets.identity, "myplan", remote=file)

    async def resolve(self, body):
        kind = body.get("kind", "deck")
        file = await self.inspect(body.get("link"))
        image = file.ext in (".jpg", ".jpeg", ".png", ".webp")
        if not (kind == "deck" and file.ext in (".pdf", ".pptx") or
                kind in ("image", "media") and image or kind in ("video", "media") and file.ext == ".mp4"):
            raise web.HTTPUnsupportedMediaType(text="Choose a file that matches the destination.")
        return file
