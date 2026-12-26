"""myPlan browser and device sessions. The booth owns its documents."""

import asyncio
import hashlib
import json
import logging
import hmac
import os
import re
import secrets
import time
from contextlib import suppress
from pathlib import Path
from urllib.parse import quote
from uuid import NAMESPACE_URL, uuid5

from aiohttp import ClientError, ClientSession, ClientTimeout, DummyCookieJar, web
from yarl import URL

import plan_demo
from plan_safety import Safety, screen_text
from access import clean, object_body, plan_defaults
from plan_assets import PlanAssets
from plan_originals import Originals
from plan_placements import Placements
from plan_sync import FileSync
from plan_canva import CanvaPackages
from plan_conflicts import CARD_KINDS, merge_plan
from plan_preparation import Preparation, lyric_boxes, slides_of
from plan_languages import check_booth, lyric_codes, song_language
from plan_library import PlanLibrary
from rehearsal import Rehearsal
from speakers import Speakers

WEB = Path(__file__).resolve().parents[1] / "apps" / "myplan" / "dist" / "web"
COOKIE = "myplan_session"
# Only the local offline cache needs a freshness deadline. PIC registration
# and its revocable device grant do not expire. Admin access is separate.
CACHE_TTL = 12 * 3600
PIC_DEVICE = -1
ADMIN_COOKIE = "myplan_admin"
ADMIN_TTL = 3600
ADMIN_PATH = "/plan/api/admin"
KEY = re.compile(r"[A-Za-z0-9_-]{1,96}\Z")
PHONE = re.compile(r"(?:\+62|62|0)8[0-9]{7,12}\Z")
PLAN_CATEGORIES = frozenset(("Song", "Liturgi", "Ayat", "PPT", "Media", "Teks rundown"))
LINK_FIELDS = frozenset(("presentationId", "name", "groupOrder"))
PLAN_EDIT_BYTES = 1024 * 1024
NO_STORE = {"Cache-Control": "no-store"}
LOG = logging.getLogger(__name__)


def json_response(value, status=200):
    return web.json_response(value, status=status, headers=NO_STORE)


class LiveLocked(web.HTTPClientError):
    status_code = 423


class MyPlan:
    canva = None
    library = None

    def __init__(self, gateway, origin, faithflow, church, *, asset_root=None):
        if not (origin and faithflow and church and KEY.fullmatch(church)):
            raise ValueError("myPlan needs an origin, a FaithFlow API URL and a church ID")
        for url in (URL(origin), URL(faithflow)):
            if not url.host or url.user or url.query_string or not (
                url.scheme == "https" or url.scheme == "http" and url.host in ("127.0.0.1", "localhost")
            ):
                raise ValueError("Use HTTPS for the myPlan origin and FaithFlow API")
        self.gateway = gateway
        self.origin = origin.rstrip("/")
        self.web_root = WEB
        if directory := os.environ.get("MP_PLAN_EXPO_DIR"):
            # Keep the configured link. Operations can replace it atomically
            # without dropping booth connections, SSE or in-flight uploads.
            self.web_root = Path(directory).absolute()
            try:
                self.active_root()
            except web.HTTPServiceUnavailable as error:
                raise ValueError("MP_PLAN_EXPO_DIR must point to a myPlan Web export") from error
        self.web_diagnostics = ""
        if dsn := os.environ.get("EXPO_PUBLIC_MYPLAN_SENTRY_DSN"):
            # The SDK posts to this project's envelope path. Do not grant the
            # entire origin, or put the public DSN key into response headers.
            match = re.fullmatch(
                r"https://[A-Za-z0-9_-]+@([A-Za-z0-9.-]+(?::[0-9]{1,5})?)((?:/[A-Za-z0-9_-]+)*)/([0-9]+)/?", dsn)
            if not match:
                raise ValueError("Use an HTTPS public myPlan Sentry DSN")
            host, prefix, project = match.groups()
            self.web_diagnostics = f"https://{host}{prefix}/api/{project}/envelope/"
        self.admin_origin = os.environ.get("MP_PLAN_ADMIN_ORIGIN", "").rstrip("/")
        if self.admin_origin:
            admin = URL(self.admin_origin)
            if not admin.host or admin.user or str(admin.origin()) != self.admin_origin or not (
                admin.scheme == "https" or admin.scheme == "http" and admin.host in ("127.0.0.1", "localhost")
            ):
                raise ValueError("MP_PLAN_ADMIN_ORIGIN must be the exact HTTPS origin of myGKBJ admin")
        self.faithflow = faithflow.rstrip("/")
        self.church = church
        self.db = gateway.db
        self.snapshot_reads = {}
        self.sending = set()
        self.operations = set()
        self.admin_sessions = {}
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_access (
              church TEXT NOT NULL, member TEXT NOT NULL,
              PRIMARY KEY(church, member));
            CREATE TABLE IF NOT EXISTS plan_sessions (
              token TEXT PRIMARY KEY, church TEXT NOT NULL, member TEXT NOT NULL,
              name TEXT NOT NULL, expires INTEGER NOT NULL,
              FOREIGN KEY(church, member) REFERENCES plan_access(church, member) ON DELETE CASCADE);
            CREATE TABLE IF NOT EXISTS plan_devices (
              session TEXT NOT NULL REFERENCES plan_sessions(token) ON DELETE CASCADE,
              booth TEXT NOT NULL REFERENCES booths(id) ON DELETE CASCADE,
              id TEXT UNIQUE NOT NULL, device TEXT NOT NULL, joined INTEGER NOT NULL,
              revoked INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(session, booth));
            CREATE INDEX IF NOT EXISTS plan_devices_booth ON plan_devices(booth, revoked);
            CREATE TABLE IF NOT EXISTS plan_access_events (
              church TEXT NOT NULL, actor TEXT NOT NULL, member TEXT NOT NULL,
              granted INTEGER NOT NULL, changed INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS plan_snapshots (
              booth TEXT PRIMARY KEY REFERENCES booths(id), payload TEXT NOT NULL, updated INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS plan_receipts (
              account TEXT NOT NULL, booth TEXT NOT NULL REFERENCES booths(id),
              operation TEXT NOT NULL, fingerprint TEXT NOT NULL, status INTEGER NOT NULL,
              result TEXT NOT NULL, expires INTEGER NOT NULL,
              PRIMARY KEY(account,booth,operation));
            CREATE INDEX IF NOT EXISTS plan_receipts_expiry ON plan_receipts(expires);
            CREATE TABLE IF NOT EXISTS plan_pending (
              booth TEXT NOT NULL REFERENCES booths(id), document TEXT NOT NULL, kind TEXT NOT NULL,
              account TEXT NOT NULL, base TEXT NOT NULL, edit TEXT NOT NULL, updated INTEGER NOT NULL,
              issue TEXT NOT NULL DEFAULT '', base_payload TEXT NOT NULL DEFAULT '',
              PRIMARY KEY(booth, document, kind));
            -- Rundowns made in myPlan, with the last revision that came from a PIC.
            CREATE TABLE IF NOT EXISTS plan_authored (
              booth TEXT NOT NULL REFERENCES booths(id) ON DELETE CASCADE,
              document TEXT NOT NULL, revision TEXT NOT NULL, PRIMARY KEY(booth, document));
        """)
        if "base_payload" not in {row["name"] for row in self.db.execute("PRAGMA table_info(plan_pending)")}:
            with self.db:
                self.db.execute("ALTER TABLE plan_pending ADD COLUMN base_payload TEXT NOT NULL DEFAULT ''")
        plan_demo.schema(self.db)
        self.safety = Safety(self)
        self.assets = PlanAssets(self, asset_root=asset_root)
        self.originals = Originals(self)
        self.assets.cleanup()
        self.gateway.plan_assets = self.assets
        self.canva = CanvaPackages(self)
        self.rehearsal = Rehearsal(self)
        self.speakers = Speakers(self)
        self.library = PlanLibrary(self)
        self.placements = Placements(self)
        self.file_sync = FileSync(self)
        self.preparation = Preparation(self)

    async def http_context(self, app):
        # Reuse connections to FaithFlow and Drive without sharing cookies between PICs.
        async with ClientSession(timeout=ClientTimeout(total=10), cookie_jar=DummyCookieJar()) as self.http:
            yield

    async def faith(self, method, path, *, data=None, token=None, query=None):
        headers = {"Accept": "application/json", "Accept-Encoding": "identity"}
        if token:
            headers["Authorization"] = token
        try:
            async with self.http.request(method, self.faithflow + path, headers=headers, json=data,
                                         params=query, allow_redirects=False) as response:
                if response.status == 429:
                    raise web.HTTPTooManyRequests()
                if token and response.status == 401:
                    raise web.HTTPUnauthorized()
                if 400 <= response.status < 500:
                    raise web.HTTPForbidden()
                if response.status >= 300:
                    LOG.warning("FaithFlow %s %s returned HTTP %s", method, path.rsplit("/", 1)[0], response.status)
                    raise web.HTTPServiceUnavailable()
                return await response.json()
        except (ClientError, TimeoutError, ValueError) as error:
            LOG.warning("FaithFlow %s %s failed: %s", method, path.rsplit("/", 1)[0], type(error).__name__)
            raise web.HTTPServiceUnavailable() from None

    def check_host(self, request):
        if request.host != URL(self.origin).authority and request.host != URL(self.origin).host:
            raise web.HTTPNotFound()

    @staticmethod
    def native(request):
        # A browser request must never turn a cookie into a bearer credential.
        if request.headers.get("X-MyPlan-Client") != "native":
            return False
        if any(h in request.headers for h in ("Origin", "Sec-Fetch-Site", "Cookie")):
            raise web.HTTPForbidden()
        return True

    def check(self, request):
        self.check_host(request)
        if self.native(request):
            return
        if (request.method not in ("GET", "HEAD") or "Origin" in request.headers) and request.headers.get("Origin") != self.origin:
            raise web.HTTPForbidden()

    def session_key(self, request, *, admin=False):
        kind = "plan-admin" if admin else "pic"
        if self.native(request):
            kind += "-device"
            scheme, _, token = request.headers.get("Authorization", "").partition(" ")
            if scheme != "Bearer":
                return ""
        else:
            token = request.cookies.get(ADMIN_COOKIE if admin else COOKIE, "")
        return self.gateway.digest(kind, self.church, token) if re.fullmatch(r"[A-Za-z0-9_-]{43}", token) else ""

    def scope(self, row):
        return self.gateway.digest("myplan-account", self.church, row["member"])

    def identity(self, request):
        self.check(request)
        key = self.session_key(request)
        if not key:
            raise web.HTTPUnauthorized()
        row = self.db.execute("SELECT * FROM plan_sessions WHERE token=? AND church=? AND (expires=-1 OR expires>?)",
                              (key, self.church, int(time.time()))).fetchone()
        expected = request.headers.get("X-MyPlan-Account")
        if not row or expected is not None and expected != self.scope(row):
            raise web.HTTPUnauthorized()
        booth = request.match_info.get("id")
        if booth and not plan_demo.allowed(row["member"], booth):
            raise web.HTTPNotFound()
        if booth and not self.device_allowed(request, row, booth):
            raise web.HTTPForbidden(text="This device was disconnected from the booth.")
        if booth and request.method in ("POST", "PUT", "PATCH") and not self.safety.accepted(row):
            raise web.HTTPPreconditionRequired(text="Review the team guidelines before sharing.")
        return row

    def device_allowed(self, request, row, booth, *, reconnect=False):
        # All booth-scoped HTTP routes (including attachments and SSE) pass
        # through identity. An account may use several devices and booths.
        key = row["token"]
        state = self.db.execute("SELECT revoked FROM plan_devices WHERE session=? AND booth=?",
                                (key, booth)).fetchone()
        if state and not (state["revoked"] and reconnect):
            return not state["revoked"]
        if not self.db.execute("SELECT 1 FROM pairings WHERE account=? AND booth=?",
                               (self.account(row), booth)).fetchone():
            return True  # paired() retains its existing not-found response.
        label = self.gateway.client(request)[0]
        if self.native(request):
            label = {"ios": "iOS", "android": "Android"}.get(request.headers.get("X-MyPlan-Platform"), "myPlan")
        with self.db:
            self.db.execute("""INSERT OR REPLACE INTO plan_devices(session,booth,id,device,joined)
                              VALUES (?,?,?,?,?)""", (key, booth, secrets.token_hex(16), label, int(time.time())))
        return True

    def devices(self, booth):
        return [dict(r) for r in self.db.execute("""
            SELECT d.id, d.device, s.name, d.joined AS time, 'myplan' AS source FROM plan_devices d
            JOIN plan_sessions s ON s.token=d.session
            JOIN pairings p ON p.booth=d.booth AND p.account=s.church||':'||s.member
            WHERE d.booth=? AND d.revoked=0 AND (s.expires=-1 OR s.expires>?)
        """, (booth, int(time.time())))]

    def disconnect(self, booth, device):
        with self.db:
            removed = self.db.execute("UPDATE plan_devices SET revoked=1 WHERE booth=? AND id=? AND revoked=0",
                                      (booth, device)).rowcount
        if removed:
            self.gateway.plans_changed(booth)
        return bool(removed)

    def remember(self, response, token):
        # Renew the HttpOnly cookie on each online identity check. The browser
        # can still evict its cookies independently of the PIC registration.
        response.set_cookie(COOKIE, token, max_age=365 * 86400, httponly=True,
                            secure=self.origin.startswith("https:"), samesite="Strict")

    def account(self, row):
        return f"{row['church']}:{row['member']}"

    async def sign_in(self, request):
        self.check(request)
        data = await object_body(request)
        stage = request.match_info["stage"]
        peer = self.gateway.client(request)[1]
        self.gateway.spend(f"pic:{stage}:{peer}", 30, 600)
        if stage == "select":
            selection, member = data.get("selectionToken"), data.get("memberId")
            if not isinstance(selection, str) or not KEY.fullmatch(selection) or not isinstance(member, str) or not KEY.fullmatch(member):
                raise web.HTTPBadRequest()
            result = await self.faith("POST", "/member-auth/select-member",
                                      data={"selection_token": selection, "member_id": member})
        else:
            phone = re.sub(r"[\s()-]", "", str(data.get("phone", "")))
            if not PHONE.fullmatch(phone):
                raise web.HTTPBadRequest(text="Enter a valid +62 mobile number.")
            body = {"phone": phone, "church_id": self.church}
            normalized = phone.removeprefix("+")
            if normalized.startswith("0"):
                normalized = "62" + normalized[1:]
            phone_key = self.gateway.digest("pic-otp", self.church, normalized)
            demo = plan_demo.lookup(self, normalized)
            if stage == "send":
                channel = data.get("channel", "whatsapp")
                if channel not in ("whatsapp", "sms"):
                    raise web.HTTPBadRequest()
                # A channel switch uses the same normalized number and quota.
                self.gateway.spend(f"pic:send:phone:{phone_key}", 4, 600)
                if demo:
                    return json_response({"sent": True, "channel": channel})
                try:
                    result = await self.faith("POST", "/member-auth/send-otp", data=body | {"channel": channel})
                except web.HTTPForbidden:
                    # Do not disclose unregistered numbers, profiles or membership.
                    result = {}
                delivered = result.get("channel_used")
                return json_response({"sent": True, "channel": delivered if delivered in ("whatsapp", "sms") else channel})
            if stage != "verify" or not re.fullmatch(r"[0-9]{4}", str(data.get("otp", ""))):
                raise web.HTTPBadRequest()
            self.gateway.spend(f"pic:verify:phone:{phone_key}", 10, 600)
            if demo:
                member_id = plan_demo.verify(self, demo, str(data["otp"]))
                return self.open_session(request, member_id, "Demo planner")
            result = await self.faith("POST", "/member-auth/verify-otp", data=body | {"otp_code": data["otp"]})
        if result.get("requires_selection"):
            rows = []
            for member in result.get("members", []):
                allowed = self.db.execute("SELECT 1 FROM plan_access WHERE church=? AND member=?",
                                          (self.church, member["id"])).fetchone()
                if allowed and not member["id"].startswith(plan_demo.MEMBER):
                    rows.append({"id": member["id"], "name": clean(member.get("full_name"), 120)})
            if not rows:
                raise web.HTTPForbidden()
            return json_response({"selectionToken": result["selection_token"], "members": rows})
        member = result.get("member") or {}
        member_id = member.get("id")
        if not isinstance(member_id, str) or member_id.startswith(plan_demo.MEMBER):
            raise web.HTTPForbidden()
        if not result.get("access_token") or member.get("church_id") != self.church or not self.db.execute(
            "SELECT 1 FROM plan_access WHERE church=? AND member=?", (self.church, member_id),
        ).fetchone():
            raise web.HTTPForbidden()
        return self.open_session(request, member_id, clean(member.get("full_name"), 120))

    def open_session(self, request, member_id, name):
        now = int(time.time())
        expires = now + CACHE_TTL if member_id.startswith(plan_demo.MEMBER) else PIC_DEVICE
        token = secrets.token_urlsafe(32)
        native = self.native(request)
        kind = "pic-device" if native else "pic"
        self.db.execute("DELETE FROM plan_sessions WHERE expires BETWEEN 0 AND ?", (now,))
        self.db.execute("DELETE FROM plan_sessions WHERE token=?", (self.session_key(request),))
        self.db.execute("INSERT INTO plan_sessions VALUES (?,?,?,?,?)",
                        (self.gateway.digest(kind, self.church, token), self.church, member_id, name, expires))
        self.db.commit()
        if native:
            return json_response({"name": name, "token": token, "expires": now + CACHE_TTL})
        response = json_response({"name": name})
        self.remember(response, token)
        return response

    async def me(self, request):
        row = self.identity(request)
        if request.method == "DELETE":
            self.db.execute("DELETE FROM plan_sessions WHERE token=?", (row["token"],))
            self.db.commit()
            result = json_response({})
            if not self.native(request):
                result.del_cookie(COOKIE)
            self.notify_account(self.account(row))
            return result
        demo = row["member"].startswith(plan_demo.MEMBER)
        if not demo and row["expires"] != PIC_DEVICE:
            # Upgrade only a still-valid pre-upgrade session.
            with self.db:
                self.db.execute("UPDATE plan_sessions SET expires=? WHERE token=?", (PIC_DEVICE, row["token"]))
        result = json_response({"name": row["name"], "account": self.scope(row),
                                "needsGuidelines": not self.safety.accepted(row),
                                "expires": row["expires"] if demo else int(time.time()) + CACHE_TTL})
        if not self.native(request):
            self.remember(result, request.cookies[COOKIE])
        return result

    def notify_account(self, account):
        for booth in self.gateway.plan_list(account):
            self.gateway.plans_changed(booth["id"])

    async def assignment(self, request):
        self.check_host(request)
        origin = request.headers.get("Origin", "")
        cross_origin = bool(self.admin_origin and origin == self.admin_origin and origin != self.origin)
        if not cross_origin:
            self.check(request)
            if origin and origin != self.origin:
                raise web.HTTPForbidden()
        headers = ({"Access-Control-Allow-Origin": origin, "Vary": "Origin"} if cross_origin else {})
        if request.method == "OPTIONS":
            if not cross_origin or request.headers.get("Access-Control-Request-Method") not in ("GET", "PUT", "DELETE"):
                raise web.HTTPForbidden()
            return web.Response(status=204, headers=headers | {
                "Access-Control-Allow-Methods": "GET, PUT, DELETE",
                "Access-Control-Allow-Headers": "Authorization", "Access-Control-Max-Age": "600",
            })
        try:
            token = request.headers.get("Authorization", "")
            if not cross_origin and (self.native(request) or not token):
                token = self.admin_token(request)
            result = await self.change_assignment(request, token)
        except web.HTTPException as error:
            error.headers.update(headers | NO_STORE)
            raise
        result.headers.update(headers)
        return result

    def admin_session_key(self, request):
        return self.session_key(request, admin=True)

    def admin_token(self, request):
        session = self.admin_sessions.get(self.admin_session_key(request))
        if not session or session[0] <= time.time():
            raise web.HTTPUnauthorized()
        return session[1]

    async def superadmin(self, token):
        if not token.startswith("Bearer ") or not 30 < len(token) < 4000:
            raise web.HTTPUnauthorized()
        admin = await self.faith("GET", "/auth/me", token=token)
        actor = admin.get("id", "")
        if admin.get("role") != "super_admin" or admin.get("is_active") is not True or not isinstance(actor, str) or not KEY.fullmatch(actor):
            raise web.HTTPForbidden()
        return admin

    async def admin_session(self, request):
        self.check(request)
        session = self.admin_session_key(request)
        if request.method == "DELETE":
            self.admin_sessions.pop(session, None)
            result = json_response({})
            if not self.native(request):
                result.del_cookie(ADMIN_COOKIE, path=ADMIN_PATH)
            return result
        if request.method == "GET":
            admin = await self.superadmin(self.admin_token(request))
            return json_response({"name": clean(admin.get("full_name"), 120) or "Superadmin"})
        peer = self.gateway.client(request)[1]
        self.gateway.spend(f"plan-admin-login:{peer}", 8, 600)
        body = await object_body(request)
        email, password = body.get("email"), body.get("password")
        if not isinstance(email, str) or not isinstance(password, str) or not 1 <= len(password) <= 1024:
            raise web.HTTPBadRequest()
        email = email.strip().lower()
        if len(email) > 254 or not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", email):
            raise web.HTTPBadRequest(text="Enter the email address linked to your myGKBJ account.")
        account = self.gateway.digest("plan-admin-email", self.church, email)
        self.gateway.spend(f"plan-admin-login-account:{account}", 5, 600)
        now = int(time.time())
        self.admin_sessions = {key: value for key, value in self.admin_sessions.items() if value[0] > now}
        if len(self.admin_sessions) >= 128 and session not in self.admin_sessions:
            raise web.HTTPServiceUnavailable()
        try:
            login = await self.faith("POST", "/auth/login",
                                     data={"email": email, "password": password, "church_id": self.church})
        except web.HTTPForbidden:
            raise web.HTTPForbidden(text="Sign-in failed. Check your myGKBJ email and password.") from None
        access = login.get("access_token", "")
        if not isinstance(access, str):
            raise web.HTTPUnauthorized()
        token = "Bearer " + access
        admin = await self.superadmin(token)
        if len(self.admin_sessions) >= 128 and session not in self.admin_sessions:
            raise web.HTTPServiceUnavailable()
        self.admin_sessions.pop(session, None)
        cookie = secrets.token_urlsafe(32)
        native = self.native(request)
        kind = "plan-admin-device" if native else "plan-admin"
        self.admin_sessions[self.gateway.digest(kind, self.church, cookie)] = (now + ADMIN_TTL, token)
        if native:
            return json_response({"name": clean(admin.get("full_name"), 120) or "Superadmin",
                                  "token": cookie, "expires": now + ADMIN_TTL})
        result = json_response({"name": clean(admin.get("full_name"), 120) or "Superadmin"})
        result.set_cookie(ADMIN_COOKIE, cookie, path=ADMIN_PATH, max_age=ADMIN_TTL,
                          httponly=True, secure=self.origin.startswith("https:"), samesite="Strict")
        return result

    async def change_assignment(self, request, token):
        self.gateway.spend(f"plan-admin:{self.gateway.client(request)[1]}", 90, 60)
        actor = (await self.superadmin(token))["id"]
        if request.method == "GET":
            query = clean(request.query.get("q"), 120)
            if len(query) < 2:
                return json_response([])
            members = await self.faith("GET", "/members/", token=token,
                                       query={"search": query, "is_active": "true", "limit": 20})
            results = []
            for member in members:
                if member.get("church_id") != self.church:
                    continue
                result = {
                    "id": member["id"], "name": clean(member.get("full_name"), 120), "canSignIn": bool(member.get("phone")),
                    "assigned": bool(self.db.execute("SELECT 1 FROM plan_access WHERE church=? AND member=?",
                                                     (self.church, member["id"])).fetchone()),
                }
                for field in ("photo_thumbnail_url", "photo_url"):
                    raw = member.get(field)
                    if not isinstance(raw, str):
                        continue
                    try:
                        photo = URL(raw)
                        if (photo.scheme == "https" and photo.host == "files.flow.gkbj.org" and photo.port == 443
                                and photo.raw_user is None and photo.raw_password is None):
                            result["photo"] = str(photo)
                            break
                    except ValueError:
                        continue
                results.append(result)
            return json_response(results)
        member_id = request.match_info["id"]
        if not KEY.fullmatch(member_id):
            raise web.HTTPBadRequest()
        member = await self.faith("GET", "/members/" + quote(member_id, safe=""), token=token)
        if member.get("church_id") != self.church:
            raise web.HTTPForbidden()
        assigned = request.method == "PUT"
        if assigned and (not member.get("is_active") or not member.get("phone")):
            raise web.HTTPUnprocessableEntity(text="Members need an active profile and a phone number.")
        operation = "INSERT OR IGNORE INTO plan_access VALUES (?,?)" if assigned else "DELETE FROM plan_access WHERE church=? AND member=?"
        with self.db:
            changed = self.db.execute(operation, (self.church, member_id)).rowcount
            if changed:
                self.db.execute("INSERT INTO plan_access_events VALUES (?,?,?,?,?)",
                                (self.church, actor, member_id, int(assigned), int(time.time())))
                if not assigned:
                    account = self.account({"church": self.church, "member": member_id})
                    self.db.execute("UPDATE plan_pending SET issue='PIC access was revoked.' WHERE account=?", (account,))
                    self.db.execute("UPDATE plan_library_queue SET issue='access' WHERE account=?", (account,))
                    self.notify_account(account)
        return json_response({"assigned": assigned})

    def paired(self, booth, account):
        if not plan_demo.allowed(account.partition(":")[2], booth):
            raise web.HTTPNotFound()
        row = next((row for row in self.gateway.plan_list(account) if row["id"] == booth), None)
        if not row:
            raise web.HTTPNotFound()
        if not row["enabled"]:
            raise web.HTTPForbidden(text="Booth access is off.")
        return row

    async def booths(self, request):
        row = self.identity(request)
        account = self.account(row)
        paired = None
        if request.method == "POST":
            if row["member"].startswith(plan_demo.MEMBER):
                raise web.HTTPForbidden(text="A demo account can only use its sample workspace.")
            paired = await self.gateway.pair(request, account, self.gateway.client(request))
            self.identity(request)
        elif request.method == "PATCH":
            self.gateway.rename_pair(request.match_info["id"], account, (await object_body(request)).get("alias"))
        booths = [item for item in self.gateway.plan_list(account)
                  if plan_demo.allowed(row["member"], item["id"])
                  and self.device_allowed(request, row, item["id"], reconnect=item["id"] == paired)]
        for item in booths:
            if item["id"] == paired:
                item["paired"] = True
        return json_response(booths)

    def check_live(self, booth, kind, identifier):
        if kind == "editRundown" and identifier and self.speakers.live(booth) == identifier:
            raise LiveLocked(text="This rundown is Live. Wait until the operator ends Live.")

    async def with_receipt(self, request, account, booth, data, save):
        """A replay after a lost HTTP response returns the same revision and undo proof."""
        operation = request.headers.get("Idempotency-Key")
        if operation is None:
            return await save()
        if not re.fullmatch(r"[A-Za-z0-9_-]{16,96}", operation):
            raise web.HTTPBadRequest(text="Invalid operation ID.")
        key = account, booth, operation
        fingerprint = hashlib.sha256(json.dumps(
            [request.method, request.path, data], sort_keys=True, separators=(",", ":")).encode()).hexdigest()
        now = int(time.time())
        existing = self.db.execute(
            "SELECT * FROM plan_receipts WHERE account=? AND booth=? AND operation=? AND expires>?",
            (*key, now)).fetchone()
        if existing:
            if existing["fingerprint"] != fingerprint:
                raise web.HTTPConflict(text="Use a new operation ID for a different edit.")
            return json_response(json.loads(existing["result"]), existing["status"])
        if key in self.operations:
            raise web.HTTPTooManyRequests(headers={"Retry-After": "1"})
        self.operations.add(key)
        try:
            response = await save()
            if 200 <= response.status < 300:
                with self.db:
                    self.db.execute("DELETE FROM plan_receipts WHERE expires<=?", (now,))
                    self.db.execute("INSERT INTO plan_receipts VALUES (?,?,?,?,?,?,?)",
                                    (*key, fingerprint, response.status, response.text, now + 72 * 3600))
            return response
        finally:
            self.operations.remove(key)

    def track(self, booth, kind, edit, reply):
        """Follow a rundown from its creation in myPlan for as long as only PICs change it."""
        done = reply.get("done") or {}
        if kind != "editRundown" or not done.get("revision"):
            return
        key, revision = (booth, done.get("id") or edit["id"]), str(done["revision"])
        with self.db:
            if str(edit["baseRevision"]) == "0":
                self.db.execute("INSERT OR REPLACE INTO plan_authored VALUES (?,?,?)", (*key, revision))
            else:
                self.db.execute("UPDATE plan_authored SET revision=? WHERE booth=? AND document=? AND revision=?",
                                (revision, *key, str(edit["baseRevision"])))

    def removable(self, booth, snapshot):
        """A PIC may delete a rundown the operator never changed and that holds no file or
        speaker invitation. Everything else needs the operator's consent."""
        if snapshot.get("planProtocol", 0) < 73:
            return []
        authored = {(r["document"], r["revision"]) for r in self.db.execute(
            "SELECT document,revision FROM plan_authored WHERE booth=?", (booth,))}
        kept = {r[0] for table in ("plan_assets", "plan_speakers", "plan_pending") for r in self.db.execute(
            f"SELECT document FROM {table} WHERE booth=?", (booth,))} | {self.speakers.live(booth)}
        return [d["id"] for d in snapshot["rundowns"] if (d["id"], str(d.get("revision", "0"))) in authored
                and d["id"] not in kept and not d.get("archived")]

    async def delete_rundown(self, request):
        account = self.account(self.identity(request))
        booth, identifier = request.match_info["id"], request.match_info["doc"]
        if not self.paired(booth, account)["online"]:
            raise web.HTTPServiceUnavailable(text="Wait for the booth to connect.")
        self.gateway.spend(f"plan-doc:{account}", 80, 60)
        revision = request.headers.get("If-Match", "").strip('"')

        def prepare(snapshot):
            self.paired(booth, self.account(self.identity(request)))
            self.check_live(booth, "editRundown", identifier)
            current = self.document(snapshot, "editRundown", identifier)
            if not current:
                raise web.HTTPNotFound()
            if str(current.get("revision", "0")) != revision or identifier not in self.removable(booth, snapshot):
                raise web.HTTPConflict(text="This rundown changed. Ask the operator to delete it.")
            return {"editRundown": {"id": identifier, "baseRevision": revision, "delete": {}}}

        response, _ = await self.gateway.plan_exchange(booth, self.gateway.client(request), prepare)
        if "error" in response:
            status = 409 if response["error"].get("code") == "ERROR_CODE_STALE_REVISION" else 422
            return json_response(response["error"], status)
        with self.db:
            self.db.execute("DELETE FROM plan_authored WHERE booth=? AND document=?", (booth, identifier))
        self.gateway.plans_changed(booth)
        return json_response({})

    def sign_request(self, checked, snapshot, name):
        """The gateway names the PIC who asks for a deletion. An older booth has no place for it."""
        doc = checked.get("replace") or {}
        if "deleteRequestedBy" not in doc:
            return
        if snapshot.get("planProtocol", 0) < 73:
            del doc["deleteRequestedBy"]
        elif doc["deleteRequestedBy"]:
            before = self.document(snapshot, "editRundown", checked["id"]).get("deleteRequestedBy")
            doc["deleteRequestedBy"] = before or name

    async def save_plan(self, request, account, booth, client, row, data):
        epoch = data.get("epoch")
        edit = data.get("edit")
        kind = data.get("kind")
        if not isinstance(epoch, str) or not isinstance(edit, dict) or kind not in ("editTemplate", "editRundown"):
            raise web.HTTPBadRequest()
        if "delete" in edit:
            raise web.HTTPBadRequest()
        if not isinstance(edit.get("id"), str):
            raise web.HTTPBadRequest()
        self.check_live(booth, kind, edit["id"])
        screen_text(edit)
        pending_token = data.get("pendingToken", "")
        if not isinstance(pending_token, str):
            raise web.HTTPBadRequest()
        prior = self.restore_source(booth, account, kind, edit, epoch, data.get("restore"))
        if not row["online"] or self.library.queue.needed(booth, edit):
            return self.enqueue(booth, account, kind, edit, epoch, prior=prior, pending_token=pending_token,
                                name=self.identity(request)["name"])
        if pending_token:
            raise web.HTTPConflict(text="Check the booth copy before saving this draft.")
        draft = None
        removed = None
        sent = None

        def prepare(snapshot):
            nonlocal draft, removed, sent
            self.paired(booth, self.account(self.identity(request)))
            self.check_live(booth, kind, edit["id"])
            if self.db.execute("SELECT 1 FROM plan_pending WHERE booth=? AND document=? AND kind=? AND account=?",
                               (booth, edit["id"], kind, account)).fetchone():
                raise web.HTTPConflict(text="Wait for the previous transfer to finish.")
            available = self.library.queue.include(booth, self.canva.include(booth, snapshot), resolving=True)
            checked = sent = self.prepare_edit(kind, edit, available, prior=prior)
            self.sign_request(checked, snapshot, self.identity(request)["name"])
            self.canva.check_delivery(booth, snapshot, checked)
            if checked["baseRevision"] == "0":
                draft = self.new_preview(checked, snapshot) or checked.get("replace")
            elif "replace" in checked:
                removed = self.removed_content(self.document(snapshot, kind, edit["id"]), checked["replace"])
            return {kind: checked}

        response, _ = await self.gateway.plan_exchange(
            booth, client, prepare, expected_epoch=epoch)
        if "error" in response:
            status = 409 if response["error"].get("code") == "ERROR_CODE_STALE_REVISION" else 422
            return json_response(response["error"], status)
        done = response["done"]
        self.track(booth, kind, sent, response)
        draft = response.get("committed", draft)
        if removed:
            proof = self.restore_signature(booth, account, kind, edit["id"], epoch, done["revision"], removed)
            done = done | {"restore": {"content": removed, "proof": proof}}
        return json_response(done | ({"draft": draft | {"revision": done["revision"]}} if draft else {}))

    async def plans(self, request):
        account = self.account(self.identity(request))
        booth = request.match_info["id"]
        row = self.paired(booth, account)
        client = self.gateway.client(request)
        self.gateway.spend(f"plan-doc:{account}", 80, 60)
        if request.method == "POST":
            data = await object_body(request.clone(client_max_size=PLAN_EDIT_BYTES))
            return await self.with_receipt(request, account, booth, data, lambda: self.save_plan(
                request, account, booth, client, row, data))
        confirmed = False
        if row["online"]:
            try:
                reading = self.snapshot_reads.get(booth)
                if reading is None:
                    reading = asyncio.create_task(self.gateway.plan_exchange(booth, client))
                    self.snapshot_reads[booth] = reading
                    reading.add_done_callback(lambda task: self.snapshot_reads.pop(booth, None))
                snapshot, epoch = await asyncio.shield(reading)
                result, now, missing = self.library.remember(booth, snapshot, epoch)
                if missing and booth not in self.library.jobs:
                    self.library.request(booth)
                confirmed = True
            except web.HTTPServiceUnavailable:
                pass
        if not confirmed:
            cached = self.db.execute("SELECT payload,updated FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
            result = json.loads(cached["payload"]) if cached else {"templates": [], "rundowns": [], "presentations": []}
            plan_defaults(result)
            now = cached["updated"] if cached else None
            self.library.mark_saved(booth, result)
        result = self.library.queue.include(booth, result)
        pending = [self.pending_payload(p, result) for p in self.db.execute(
            "SELECT * FROM plan_pending WHERE booth=? AND account=?", (booth, account),
        )]
        files = self.assets.shelf(booth)
        self.assets.mark_usage(booth, files, result, pending)
        speakers = self.speakers.for_pic(booth)
        media = self.library.media(booth)
        self.originals.include(booth, result.get("presentations", []), media)
        return json_response(result | {
            "speakerOrigin": self.gateway.origin, "speakers": speakers,
            "liveRundown": self.speakers.live(booth),
            "rehearsals": self.rehearsal.rundowns(booth, result, pending, files, speakers),
            "confirmed": confirmed, "checkedAt": now, "pending": pending,
            "lyricScreens": self.preparation.screens(booth, snapshot) if confirmed else [],
            "libraryQueue": True, "serverScripture": bool(self.gateway.lyrics_core),
            "features": [*result.get("features", []), "editNewDraft", *(["drive"] if self.assets.drive.enabled else []),
                         *(["canvaMedia"] if self.canva.media_enabled else []),
                         *(["serverCanva"] if self.canva.available(booth, confirmed) else [])],
            "draftKey": self.gateway.digest("local-draft", booth, account),
            "removable": self.removable(booth, result) if confirmed else [],
            "placements": self.placements.list(booth, account), "mediaCatalog": media,
            "attachments": files,
        })

    async def compare_draft(self, request):
        """Compare a recovered local edit with the current booth copy. Never write here."""
        account = self.account(self.identity(request))
        booth = request.match_info["id"]
        if not self.paired(booth, account)["online"]:
            raise web.HTTPConflict(text="Connect the booth to compare the two versions.")
        self.gateway.spend(f"plan-compare:{account}", 20, 60)
        data = await object_body(request.clone(client_max_size=2 * PLAN_EDIT_BYTES))
        kind, base, draft = (data.get(key) for key in ("kind", "base", "draft"))
        if kind not in ("editRundown", "editTemplate") or not isinstance(base, dict) or not isinstance(draft, dict):
            raise web.HTTPBadRequest()
        identifier = base.get("id")
        if not isinstance(identifier, str) or identifier != draft.get("id"):
            raise web.HTTPBadRequest()
        choices = data.get("choices", {})
        if not isinstance(choices, dict) or any(value not in ("draft", "booth") for value in choices.values()):
            raise web.HTTPBadRequest()
        snapshot, epoch = await self.gateway.plan_exchange(booth, self.gateway.client(request))
        current = self.document(snapshot, kind, identifier)
        if not current or current.get("archived"):
            raise web.HTTPConflict(text="Card unavailable. Check the latest version.")
        token = self.fingerprint(current)
        if choices and data.get("token") != token:
            raise web.HTTPConflict(text="The booth copy changed. Compare the versions again.")
        try:
            merged, conflicts = merge_plan(base, draft, current, choices)
        except (KeyError, IndexError, AttributeError, TypeError, ValueError):
            raise web.HTTPBadRequest(text="myPlan cannot read this draft.") from None
        if choices and set(choices) != {conflict["key"] for conflict in conflicts}:
            raise web.HTTPConflict(text="Select a version for each change.")
        # A following save uses the normal revision check and the current booth's
        # protected content. The browser's base is only a comparison input.
        return json_response({"base": current, "draft": merged, "conflicts": conflicts, "token": token, "epoch": epoch})

    @staticmethod
    def document(snapshot, kind, identifier):
        docs = "templates" if kind == "editTemplate" else "rundowns"
        return next((doc for doc in snapshot.get(docs, []) if doc["id"] == identifier), {})

    @staticmethod
    def fingerprint(doc):
        return hashlib.sha256(json.dumps(
            {k: v for k, v in doc.items() if k not in ("revision", "progress")}, sort_keys=True,
        ).encode()).hexdigest()

    @staticmethod
    def removed_content(before, after):
        # Undo can restore media, cues and slide ranges only from a booth copy.
        segments = {s["id"] for s in after["segments"]}
        cards = {i["id"] for s in after["segments"] for i in s.get("items", [])}
        removed = []
        for segment in before.get("segments", []):
            missing = [i for i in segment.get("items", []) if i["id"] not in cards]
            if missing or segment["id"] not in segments:
                removed.append(segment | {"items": missing})
        return json.dumps({"segments": removed}, separators=(",", ":")) if removed else None

    def restore_signature(self, booth, account, kind, document, epoch, revision, content):
        scope = json.dumps([booth, account, kind, document, epoch, str(revision)])
        return self.gateway.digest("plan-undo", scope, content)

    def restore_source(self, booth, account, kind, edit, epoch, restore):
        if restore is None:
            return None
        if not isinstance(restore, dict):
            raise web.HTTPBadRequest()
        content, proof = restore.get("content"), restore.get("proof")
        if not isinstance(content, str) or not isinstance(proof, str) or not proof.isascii() or not hmac.compare_digest(
            self.restore_signature(booth, account, kind, edit["id"], epoch, edit.get("baseRevision"), content), proof
        ):
            raise web.HTTPUnprocessableEntity(text="Card restore failed. Check the latest booth copy.")
        return json.loads(content)

    @staticmethod
    def conflict_token(row, booth_doc):
        return hashlib.sha256((row["edit"] + MyPlan.fingerprint(booth_doc)).encode()).hexdigest()

    @staticmethod
    def pending_token(row):
        return hashlib.sha256(row["edit"].encode()).hexdigest()

    @staticmethod
    def pending_edit(row):
        edit = json.loads(row["edit"])
        base = json.loads(row["base_payload"]) if row["base_payload"] else None
        original = edit.get("restore") if "copyOrigin" in edit else base
        if original and "replace" in edit:
            # The queue holds a validated replacement. A missing timer there means
            # removal, while a missing timer in an incoming edit means unchanged.
            timed = {s["id"] for s in original.get("segments", []) if s.get("media", {}).get("stageTimerSeconds")}
            for segment in edit["replace"]["segments"]:
                if segment["id"] in timed:
                    segment.setdefault("media", {}).setdefault("stageTimerSeconds", None)
        return edit, base

    def pending_payload(self, row, snapshot):
        edit, base = self.pending_edit(row)
        draft = edit.get("preview", edit.get("replace"))
        result = {"id": row["document"], "kind": row["kind"], "issue": row["issue"], "draft": draft,
                  "pendingToken": self.pending_token(row)}
        booth_doc = self.document(snapshot, row["kind"], row["document"])
        if row["issue"] and base and draft and booth_doc and not booth_doc.get("archived"):
            _, conflicts = merge_plan(base, draft, booth_doc)
            if conflicts:
                result |= {"conflicts": conflicts, "conflictToken": self.conflict_token(row, booth_doc)}
        return result

    @staticmethod
    def new_preview(edit, snapshot):
        if "create" not in edit:
            return None
        create = edit["create"]
        template = MyPlan.document(snapshot, "editTemplate", create["templateId"])
        segments = [
            segment | {"fromTemplate": True, "items": [
                item | {"level": "ITEM_LEVEL_TEMPLATE"} for item in segment.get("items", [])
            ]} for segment in template.get("segments", [])
        ]
        return create | {"id": edit["id"], "revision": "0", "segments": segments}

    def enqueue(self, booth, account, kind, edit, epoch, *, prior=None, pending_token="", name=""):
        if (booth, kind, edit["id"]) in self.sending:
            raise web.HTTPConflict(text="The booth is receiving this transfer. Wait for confirmation.")
        cached = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
        if not cached:
            raise web.HTTPServiceUnavailable(text="myPlan does not have a copy from this booth.")
        snapshot = json.loads(cached["payload"])
        if snapshot["epoch"] != epoch:
            raise web.HTTPConflict(text="Load the latest version before saving.")
        base = self.document(snapshot, kind, edit["id"])
        base_hash = self.fingerprint(base)
        previous = self.db.execute(
            "SELECT account,base,issue,edit FROM plan_pending WHERE booth=? AND document=? AND kind=?",
            (booth, edit["id"], kind),
        ).fetchone()
        origin = None
        if previous:
            if previous["account"] != account or previous["base"] != base_hash or previous["issue"]:
                raise web.HTTPConflict(text="Review the changes first.")
            queued = json.loads(previous["edit"])
            prior = prior or queued.get("restore")
            if not base and "replace" in edit:
                # A copy has stable new card IDs before the first booth receipt.
                # Derive protected media, ranges and cues only from our own pinned copy.
                origin = queued.get("copyOrigin") or queued.get("copyFrom")
                if origin:
                    prior = queued.get("restore") or {"segments": queued["preview"]["segments"]}
        available = self.library.queue.include(booth, self.canva.include(booth, snapshot), resolving=True)
        checked = self.prepare_edit(kind, edit, available, prior=prior)
        self.sign_request(checked, snapshot, name)
        if prior:
            checked["restore"] = prior
        if origin:
            checked.update(copyOrigin=origin, sourceFingerprint=queued["sourceFingerprint"])
        if "copyFrom" in edit:
            source = self.document(snapshot, edit["copyFrom"]["kind"], edit["copyFrom"]["id"])
            checked = {key: checked[key] for key in ("id", "baseRevision")} | {
                "copyFrom": edit["copyFrom"], "sourceFingerprint": self.fingerprint(source), "preview": checked["replace"],
            }
        elif preview := self.new_preview(checked, snapshot):
            checked["preview"] = preview
        # Offline edits share one booth revision. Match the queued version as well
        # so that a second tab cannot overwrite it. A lost response can be retried.
        row = {"document": checked["id"], "kind": kind, "edit": json.dumps(checked),
               "issue": "", "base_payload": json.dumps(base)}
        if pending_token != (self.pending_token(previous) if previous else ""):
            if not previous or previous["edit"] != row["edit"]:
                raise web.HTTPConflict(text="The transfer changed. Wait for the booth to compare versions.")
        with self.db:
            self.db.execute("""INSERT OR REPLACE INTO plan_pending
                (booth,document,kind,account,base,edit,updated,issue,base_payload) VALUES (?,?,?,?,?,?,?,?,?)""",
                            (booth, checked["id"], kind, account, base_hash, row["edit"],
                             int(time.time()), "", row["base_payload"]))
        return json_response(self.pending_payload(row, snapshot) | {"queued": True}, 202)

    async def pending(self, request):
        account = self.account(self.identity(request))
        booth, kind, identifier = (request.match_info[k] for k in ("id", "kind", "document"))
        device = self.paired(booth, account)
        key = (booth, kind, identifier)
        if key in self.sending:
            raise web.HTTPConflict(text="The booth is receiving this transfer. Wait for confirmation.")
        if request.method == "POST":
            if not device["online"]:
                raise web.HTTPServiceUnavailable(text="Wait for the booth to connect.")
            body = await object_body(request)
            choices, token = body.get("choices"), body.get("conflictToken")
            if not isinstance(choices, dict) or not isinstance(token, str) or any(
                value not in ("draft", "booth") for value in choices.values()
            ):
                raise web.HTTPBadRequest()
            row = self.db.execute("SELECT * FROM plan_pending WHERE booth=? AND document=? AND kind=? AND account=?",
                                  (booth, identifier, kind, account)).fetchone()
            if key in self.sending or not row or not row["issue"]:
                raise web.HTTPConflict(text="The draft changed. Load the latest version.")

            def resolve(snapshot):
                self.paired(booth, self.account(self.identity(request)))
                self.check_live(booth, kind, identifier)
                existing = self.document(snapshot, kind, identifier)
                queued = self.db.execute("SELECT 1 FROM plan_pending WHERE booth=? AND document=? AND kind=? AND account=? AND edit=?",
                                         (booth, identifier, kind, account, row["edit"])).fetchone()
                if not queued or not existing or existing.get("archived") or token != self.conflict_token(row, existing):
                    raise web.HTTPConflict(text="The booth version changed. Reopen the review.")
                return self.replay(row, snapshot, choices=choices)

            self.sending.add(key)
            try:
                response, _ = await self.gateway.plan_exchange(booth, self.gateway.client(request), resolve)
            finally:
                self.sending.discard(key)
            if "error" in response:
                error = response["error"]
                return json_response(error, 409 if error.get("code") == "ERROR_CODE_STALE_REVISION" else 422)
            self.finish_pending(row, "")
            return json_response(response["done"])
        row = self.db.execute("SELECT edit FROM plan_pending WHERE booth=? AND document=? AND kind=? AND account=?",
                              (booth, identifier, kind, account)).fetchone()
        if row and request.query.get("version") != self.pending_token(row):
            raise web.HTTPConflict(text="The transfer changed. Review the latest version before canceling.")
        with self.db:
            result = self.db.execute(
                "DELETE FROM plan_pending WHERE booth=? AND document=? AND kind=? AND account=?",
                (booth, identifier, kind, account),
            )
            if not result.rowcount:
                raise web.HTTPNotFound()
            self.db.execute("DELETE FROM plan_placements WHERE booth=? AND document=? AND kind=? AND account=?",
                            (booth, identifier, kind, account))
        self.gateway.plans_changed(booth)
        return json_response({})

    def replay(self, row, snapshot, *, choices=None):
        kind = row["kind"]
        existing = self.document(snapshot, kind, row["document"])
        edit, base = self.pending_edit(row)
        origin = edit.get("copyOrigin") or edit.get("copyFrom")
        if origin and not existing:
            source = self.document(snapshot, origin["kind"], origin["id"])
            if not source or self.fingerprint(source) != edit["sourceFingerprint"]:
                raise web.HTTPConflict(text="The original rundown or template changed. Copy the latest version.")
            origin["revision"] = source.get("revision", "0")
        prior = edit.get("restore")
        if self.fingerprint(existing) != row["base"]:
            if not base or not edit.get("replace") or not existing or existing.get("archived"):
                raise web.HTTPConflict(text="The booth has a newer version. Review it before saving.")
            merged, conflicts = merge_plan(base, edit["replace"], existing, choices)
            prior = {"segments": (prior or {}).get("segments", []) + base.get("segments", [])}
            if conflicts and choices is None:
                raise web.HTTPConflict(text="For each field, select the version to keep.")
            if choices is not None and {conflict["key"] for conflict in conflicts} != set(choices):
                raise web.HTTPConflict(text="Review every changed field.")
            edit["replace"] = merged
        edit["baseRevision"] = existing.get("revision", "0")
        available = self.canva.include(row["booth"], snapshot) if self.canva else snapshot
        if self.library:
            if self.library.queue.needed(row["booth"], edit):
                raise web.HTTPServiceUnavailable()
            available = self.library.queue.include(row["booth"], available, resolving=True)
        checked = self.prepare_edit(kind, edit, available, prior=prior)
        if self.canva:
            self.canva.check_delivery(row["booth"], snapshot, checked)
        return {kind: checked}

    def ready_transfers(self, online):
        # A disconnected booth must not occupy any of the 40 dispatch slots.
        slots = ",".join("?" for _ in online)
        return self.db.execute(f"""
            SELECT p.* FROM plan_pending p WHERE p.rowid IN (
                SELECT (SELECT rowid FROM plan_pending WHERE booth=b.id AND issue=''
                        AND NOT (kind='editRundown' AND document=COALESCE(
                          (SELECT document FROM plan_live_rundown WHERE booth=b.id),''))
                        AND NOT EXISTS (SELECT 1 FROM plan_library_queue q
                            WHERE q.booth=b.id AND instr(plan_pending.edit, '"'||q.item||'"')>0
                              AND EXISTS (SELECT 1 FROM json_each(plan_pending.edit,'$.replace.segments') s,
                                  json_each(s.value,'$.items') i
                                  WHERE json_extract(i.value,'$.presentation.presentationId')=q.item))
                        ORDER BY updated,rowid LIMIT 1)
                FROM booths b WHERE b.enabled AND b.id IN ({slots})
            ) ORDER BY p.updated,p.rowid LIMIT 40""", tuple(online)).fetchall()

    def authorized_replay(self, row, snapshot):
        # The plan exchange can wait behind another request after dequeue.
        # Check the current grant, pairing, queue entry and Live state here.
        self.paired(row["booth"], row["account"])
        if not self.db.execute("""
                SELECT 1 FROM plan_pending p JOIN plan_access a ON a.church || ':' || a.member=p.account
                WHERE p.booth=? AND p.kind=? AND p.document=? AND p.account=? AND p.edit=?
                  AND p.issue='' AND a.church=?""", (row["booth"], row["kind"], row["document"],
                                                    row["account"], row["edit"], self.church)).fetchone():
            raise web.HTTPConflict(text="PIC access was revoked or this draft changed.")
        self.check_live(row["booth"], row["kind"], row["document"])
        return self.replay(row, snapshot)

    async def sync_worker(self):
        clean_at = 0
        while True:
            with suppress(TimeoutError):
                await asyncio.wait_for(self.file_sync.wake.wait(), 4)
            self.file_sync.wake.clear()
            now = int(time.time())
            if now >= clean_at:
                with self.db:
                    self.db.execute("DELETE FROM plan_receipts WHERE expires<=?", (now,))
                    self.db.execute("DELETE FROM plan_sessions WHERE expires BETWEEN 0 AND ?", (now,))
                self.assets.uploads.cleanup()
                self.assets.cleanup()
                clean_at = now + 3600
            online = set(self.gateway.controls) - self.gateway.plan_busy
            if not online:
                continue
            # Commit the structure and notes first. A draft waiting for a
            # library entry must still let the library worker prepare it.
            for p in self.ready_transfers(online):
                booth, kind, identifier = p["booth"], p["kind"], p["document"]
                key = (booth, kind, identifier)
                if not self.db.execute("SELECT 1 FROM plan_pending WHERE booth=? AND kind=? AND document=? AND edit=? AND account=? AND issue=''",
                                       (*key, p["edit"], p["account"])).fetchone():
                    continue
                owner = p["account"].removeprefix(self.church + ":")
                if not self.db.execute("SELECT 1 FROM plan_access WHERE church=? AND member=?",
                                       (self.church, owner)).fetchone():
                    self.finish_pending(p, "PIC access was revoked.")
                    continue
                self.sending.add(key)
                sent = {}

                def replay(snapshot):
                    sent.update(self.authorized_replay(p, snapshot))
                    return sent
                try:
                    reply, _ = await self.gateway.plan_exchange(booth, ("myPlan", "", ""), replay)
                except web.HTTPConflict as error:
                    self.finish_pending(p, error.text)
                    continue
                except (web.HTTPServiceUnavailable, web.HTTPTooManyRequests, LiveLocked):
                    continue
                except web.HTTPException:
                    self.finish_pending(p, "The booth declined this draft.")
                    continue
                finally:
                    self.sending.discard(key)
                if kind in sent:
                    self.track(booth, kind, sent[kind], reply)
                self.finish_pending(p, "The booth declined this revision." if "error" in reply else "")

            self.library.dispatch(online)
            ready = {b for b in online if not self.assets.metadata_pending(b)}
            await self.speakers.dispatch(ready)
            self.placements.dispatch(ready)
            for booth in ready & self.gateway.plan_file_booths:
                control = self.gateway.controls.get(booth)
                if control and booth in self.file_sync.deferred:
                    await self.assets.kick(booth, control)

    def finish_pending(self, row, issue):
        values = (row["booth"], row["document"], row["kind"], row["edit"], row["account"])
        with self.db:
            if issue:
                self.db.execute("UPDATE plan_pending SET issue=? WHERE booth=? AND document=? AND kind=? AND edit=? AND account=?",
                                (issue, *values))
            else:
                self.db.execute("DELETE FROM plan_pending WHERE booth=? AND document=? AND kind=? AND edit=? AND account=?", values)
        self.gateway.plans_changed(row["booth"])
        self.file_sync.wake.set()

    async def watch(self, request):
        row = self.identity(request)
        booth = request.match_info["id"]
        if not any(b["id"] == booth for b in self.gateway.plan_list(self.account(row))):
            raise web.HTTPNotFound()
        listeners = self.gateway.plan_watchers.setdefault(booth, set())
        if len(listeners) >= 24:
            raise web.HTTPTooManyRequests()
        changed = asyncio.Event()
        listeners.add(changed)
        stream = web.StreamResponse(headers=NO_STORE | {
            "Content-Type": "text/event-stream; charset=utf-8", "X-Accel-Buffering": "no",
        })
        try:
            await stream.prepare(request)
            await stream.write(b": Ready\n\n")
            speakers = self.gateway.remote.speakers
            last_status = None if speakers and speakers.live(booth) else {}
            last_activity = None if self.file_sync.activity.get(booth) else {}
            last_sent = time.monotonic()
            while not self.gateway.stopping:
                if last_status is not None and last_activity is not None:
                    # An upload may begin after a quiet manifest. Sample a capable
                    # booth without sending a full snapshot for each byte tick.
                    ticking = last_status or last_activity or self.file_sync.enabled(booth)
                    with suppress(TimeoutError):
                        await asyncio.wait_for(changed.wait(), 1 if ticking else 15)
                if self.gateway.stopping:
                    break
                try:
                    self.identity(request)
                    if not any(b["id"] == booth for b in self.gateway.plan_list(self.account(row))):
                        raise web.HTTPUnauthorized()
                except web.HTTPForbidden:
                    await stream.write(b"event: disconnected\ndata: {}\n\n")
                    break
                except web.HTTPUnauthorized:
                    await stream.write(b"event: expired\ndata: {}\n\n")
                    break
                update = changed.is_set()
                changed.clear()
                status = speakers.service_status(booth) if speakers else {}
                if status != last_status:
                    await stream.write(("event: service\ndata: " + json.dumps(status) + "\n\n").encode())
                    last_status = status
                    last_sent = time.monotonic()
                # A byte tick must not reload the rundown or mutate offline drafts.
                activity = self.file_sync.activity.get(booth, {})
                if activity != last_activity:
                    await stream.write(("event: transfers\ndata: " + json.dumps(activity) + "\n\n").encode())
                    last_activity = activity
                    last_sent = time.monotonic()
                if update or time.monotonic() - last_sent >= 14:
                    last_sent = time.monotonic()
                    await stream.write(b"event: booth\ndata: {}\n\n" if update else b": Keepalive\n\n")
        except (ConnectionError, RuntimeError):
            pass
        finally:
            listeners.discard(changed)
            if not listeners:
                self.gateway.plan_watchers.pop(booth, None)
        return stream

    async def sync_context(self, _):
        task = asyncio.create_task(self.sync_worker())
        try:
            yield
        finally:
            task.cancel()
            await self.file_sync.close()
            await self.placements.close()
            await self.library.close()
            await asyncio.gather(task, return_exceptions=True)

    @staticmethod
    def planned_text(source, original, key, limit=160, fallback=""):
        value = source.get(key, original.get(key, ""))
        if not isinstance(value, str):
            raise web.HTTPBadRequest()
        if key in original and value == original[key]:
            return value
        if len(value) > limit:
            raise web.HTTPBadRequest(text="Check the length of the text.")
        return value.strip() or fallback

    @staticmethod
    def planned_value(source, original, name, maximum):
        value = source.get(name, original.get(name))
        if value is not None and (type(value) is not int or not 0 <= value <= maximum):
            raise web.HTTPBadRequest(text="Invalid time or duration. Check the values and try again.")
        return value

    @staticmethod
    def planned_placement(value, item_id):
        if value is None:
            return None
        if not isinstance(value, dict):
            raise web.HTTPBadRequest()
        anchor = value.get("anchorItemId")
        position = value.get("position")
        slide = value.get("slideIndex")
        if (not isinstance(anchor, str) or not anchor.strip() or anchor == item_id or len(anchor.encode()) > 128 or
                position not in ("PLAN_POSITION_BEFORE", "PLAN_POSITION_AFTER") or
                slide is not None and (type(slide) is not int or not 0 <= slide < 10_000)):
            raise web.HTTPBadRequest(text="Select a reference card and choose Before or After.")
        return {"anchorItemId": anchor, "position": position, **({"slideIndex": slide} if slide is not None else {})}

    @staticmethod
    def prepare_edit(kind, edit, snapshot, *, prior=None):
        document_id = edit.get("id", "")
        revision = str(edit.get("baseRevision", "0"))
        if (not isinstance(document_id, str) or not re.fullmatch(r"[0-9]{1,20}", revision)
                or sum(k in edit for k in ("create", "copyFrom", "replace")) != 1):
            raise web.HTTPBadRequest()
        current = MyPlan.document(snapshot, kind, document_id)
        if current.get("archived"):
            raise web.HTTPConflict(text="This rundown is archived.")
        if str(current.get("revision", "0")) != revision:
            raise web.HTTPConflict(text="This rundown or template changed. Load the latest version.")
        if not current and not KEY.fullmatch(document_id):
            raise web.HTTPBadRequest()
        other = "editTemplate" if kind == "editRundown" else "editRundown"
        if not current and MyPlan.document(snapshot, other, document_id):
            raise web.HTTPConflict(text="A rundown or template already uses this ID.")
        base = {"id": document_id, "baseRevision": revision}
        if "copyFrom" in edit:
            if current or not isinstance(edit["copyFrom"], dict):
                raise web.HTTPBadRequest()
            copy_from = edit["copyFrom"]
            source_kind = copy_from.get("kind")
            if source_kind not in ("editRundown", "editTemplate"):
                raise web.HTTPBadRequest()
            origin = MyPlan.document(snapshot, source_kind, copy_from.get("id"))
            if not origin or str(origin.get("revision", "0")) != str(copy_from.get("revision")):
                raise web.HTTPConflict(text="The original changed. Open the latest version to make a copy.")
            return base | {"replace": MyPlan.copy_document(kind, document_id, copy_from, origin)}
        if kind == "editRundown" and "create" in edit:
            if current or not isinstance(edit["create"], dict):
                raise web.HTTPBadRequest()
            new = edit["create"]
            template = next((t for t in snapshot.get("templates", []) if t["id"] == new.get("templateId")), None)
            if not template:
                raise web.HTTPBadRequest()
            create = {"templateId": template["id"], "name": MyPlan.planned_text(new, {}, "name", fallback=template.get("name", "")),
                      "date": MyPlan.planned_text(new, {}, "date", 10)}
            for key in ("startMinute", "targetEndMinute"):
                value = MyPlan.planned_value(new, {}, key, 1439)
                if value is not None:
                    create[key] = value
            return base | {"create": create}
        source = edit.get("replace")
        if (not isinstance(source, dict) or not isinstance(source.get("segments"), list)
                or source.get("id", document_id) != document_id
                or len(source["segments"]) > max(90, len(current.get("segments", [])))):
            raise web.HTTPBadRequest()
        known_segments = (prior or {}).get("segments", []) + current.get("segments", [])
        old_segments = {s["id"]: s for s in known_segments}
        old_items = {i["id"]: i for s in known_segments for i in s.get("items", [])}
        library = {p["id"]: p for p in snapshot.get("presentations", [])}
        segments, seen_segments, seen_items, changed_placements = [], set(), set(), []
        max_items = max(1200, sum(len(s.get("items", [])) for s in current.get("segments", [])))
        inherited = {s["id"]: [i["id"] for i in s.get("items", []) if i.get("level") in ("ITEM_LEVEL_TEMPLATE", 1)]
                     for s in current.get("segments", [])}
        for seg in source["segments"]:
            if not isinstance(seg, dict) or not isinstance(seg.get("id"), str) or not isinstance(seg.get("items", []), list):
                raise web.HTTPBadRequest()
            sid = seg["id"]
            if not current and kind == "editTemplate" and sid == document_id:
                # Older offline drafts reused the template ID for their first section.
                sid = str(uuid5(NAMESPACE_URL, f"myplan/{document_id}/segment/{sid}"))
            original = old_segments.get(sid, {})
            if sid in seen_segments or sid in seen_items or (not original and not KEY.fullmatch(sid)):
                raise web.HTTPBadRequest()
            seen_segments.add(sid)
            items = []
            locked_at = []
            for item in seg.get("items", []):
                if not isinstance(item, dict) or not isinstance(item.get("id"), str):
                    raise web.HTTPBadRequest()
                iid = item["id"]
                old = old_items.get(iid, {})
                if (iid in seen_items or iid in seen_segments or len(seen_items) >= max_items
                        or kind == "editTemplate" and iid == document_id or not old and not KEY.fullmatch(iid)):
                    raise web.HTTPBadRequest()
                seen_items.add(iid)
                if old.get("level") in ("ITEM_LEVEL_TEMPLATE", 1):
                    locked_at.append(len(items))
                    items.append(old)
                    continue
                new = old.copy() if old else {"id": iid}
                previous = old.get("presentation", {})
                proposed = item.get("presentation")
                kinds = CARD_KINDS.intersection(item)
                if len(kinds) > 1 or "presentation" in item and not isinstance(proposed, dict):
                    raise web.HTTPBadRequest()
                if old and kinds and not kinds.intersection(old) and (
                        kinds - {"presentation", "placeholder"} or not ("presentation" in old or "placeholder" in old)):
                    raise web.HTTPConflict(text="Edit this presentation in myPresenter.")
                if not old and any(key in item for key in ("media", "cue", "stageNote")):
                    raise web.HTTPUnprocessableEntity(text="Restore this card in myPresenter.")
                if not old and "laptop" in item and snapshot.get("planProtocol", 0) < 75:
                    raise web.HTTPConflict(text="Update myPresenter at the booth to add the speaker's laptop.")
                # Keep the card ID. A file, note or position can already refer to this card.
                change_link = bool(old) and (
                    proposed is not None and ("placeholder" in old or proposed.get("presentationId") != previous.get("presentationId"))
                    or "placeholder" in item and "presentation" in old
                )
                if change_link and old.get("sequenceId"):
                    raise web.HTTPConflict(text="Open Arrange slides & videos to change this sequence.")
                if change_link:
                    # Only a simple library link can be replaced. The booth owns local paths,
                    # slide ranges, display overrides, media, and cues.
                    if not snapshot.get("planCategories") or not (
                        "placeholder" in old or previous.get("presentationId") and LINK_FIELDS.issuperset(previous)
                    ):
                        raise web.HTTPConflict(text="Edit this presentation in myPresenter.")
                    new.pop("placeholder", None)
                    new.pop("presentation", None)
                    new.pop("planningTitle", None)
                if "laptop" in new or "laptop" in item:
                    # Only the title is planned. The booth shows the code and owns the connection.
                    new["laptop"] = MyPlan.planned_text(item, old, "laptop", fallback="Speaker's laptop")
                elif "placeholder" in new or (not old or change_link) and proposed is None:
                    new["placeholder"] = MyPlan.planned_text(item, old, "placeholder", fallback="Untitled item")
                elif not old or change_link:
                    pid = proposed.get("presentationId")
                    if not isinstance(pid, str) or pid not in library:
                        raise web.HTTPBadRequest(text="Select a presentation from the booth library.")
                    new["presentation"] = {"presentationId": library[pid].get("targetId", pid),
                                           "name": library[pid].get("name", "")}
                # Derive the category even for a direct pick, an older booth card
                # or an offline replay that sent only the source ID.
                linked_card = "presentation" in new or "media" in new
                if change_link or "libraryCategory" in item or "planningTitle" in item or (linked_card and snapshot.get("planCategories")):
                    if not snapshot.get("planCategories"):
                        raise web.HTTPConflict(text="Update myPresenter at the booth to use card categories.")
                    category = item.get("libraryCategory", old.get("libraryCategory", ""))
                    title = item.get("planningTitle", new.get("planningTitle", ""))
                    if not isinstance(category, str) or (category and category not in PLAN_CATEGORIES) or not isinstance(title, str):
                        raise web.HTTPBadRequest(text="Select a library category.")
                    linked = library.get(new.get("presentation", {}).get("presentationId"), {})
                    linked_category = "Media" if "media" in new else linked.get("library", "")
                    linked_category = {"SING": "Song", "Liturgy": "Liturgi", "Ayat Alkitab": "Ayat",
                                       "Bible passage": "Ayat"}.get(linked_category, linked_category)
                    if (change_link or not old) and proposed is not None and linked_category not in PLAN_CATEGORIES:
                        raise web.HTTPBadRequest(text="Select a presentation from the booth library.")
                    if linked_category in PLAN_CATEGORIES:
                        if item.get("libraryCategory") and category != linked_category and (
                            not old or change_link or category != old.get("libraryCategory")
                        ):
                            raise web.HTTPBadRequest(text="Select a presentation from this library category.")
                        category = linked_category
                    if "placeholder" in new:
                        title = new.get("planningTitle", "") if new["placeholder"] == old.get("placeholder") else ""
                    new |= {"libraryCategory": category, "planningTitle": MyPlan.planned_text({"planningTitle": title}, new, "planningTitle")}
                if "presentation" in new and isinstance(item.get("presentation"), dict):
                    order = proposed.get("groupOrder", new["presentation"].get("groupOrder", []))
                    if order != new["presentation"].get("groupOrder", []):
                        if (not isinstance(order, list) or len(order) > 150 or
                                not all(isinstance(g, str) and 0 < len(g) <= 128 for g in order)):
                            raise web.HTTPBadRequest(text="Check the song order.")
                        new["presentation"] = new["presentation"] | {"groupOrder": order}
                if "sungLanguage" in item or "sungLanguage" in old:
                    code = item.get("sungLanguage", old.get("sungLanguage", ""))
                    if code and not song_language(code) or code and new.get("libraryCategory") != "Song":
                        raise web.HTTPBadRequest(text="Check the song language. Only song cards can have a language.")
                    if code != old.get("sungLanguage"):
                        check_booth(snapshot, code)
                    if snapshot.get("planProtocol", 0) >= 42:
                        new["sungLanguage"] = code
                    elif code or old.get("sungLanguage"):
                        raise web.HTTPConflict(text="Update myPresenter at the booth to send the song language.")
                if "liturgyText" in item or "liturgyText" in old:
                    manuscript = item.get("liturgyText", old.get("liturgyText", ""))
                    if not isinstance(manuscript, str) or len(manuscript) > 20000:
                        raise web.HTTPBadRequest(text="Use up to 20,000 characters for the reading.")
                    if manuscript.strip() and new.get("libraryCategory") != "Liturgi":
                        raise web.HTTPBadRequest(text="Clear the reading before you change the category.")
                    if snapshot.get("planProtocol", 0) < 42:
                        if manuscript.strip() or old.get("liturgyText"):
                            raise web.HTTPConflict(text="Update myPresenter at the booth to send the reading.")
                    else:
                        new["liturgyText"] = manuscript.strip()
                for key in ("speaker", "topic"):
                    if key in item or key in old:
                        value = item.get(key, old.get(key, ""))
                        if not isinstance(value, str) or len(value.strip()) > 160 or re.search(r"[\x00-\x1f\x7f-\x9f]", value.strip()):
                            raise web.HTTPBadRequest(text="Use up to 160 characters for the speaker name and the title.")
                        if snapshot.get("planProtocol", 0) >= 75:
                            new[key] = value.strip()
                        elif value.strip() or old.get(key):
                            raise web.HTTPConflict(text="Update myPresenter at the booth to send the speaker name and title.")
                note = item.get("operatorNote", old.get("operatorNote", ""))
                if not isinstance(note, str) or len(note) > max(4000, len(old.get("operatorNote", ""))):
                    raise web.HTTPBadRequest()
                duration = MyPlan.planned_value(item, old, "durationSeconds", 86_400)
                if duration is not None or "durationSeconds" in item:
                    new["durationSeconds"] = duration
                if "placement" in item:
                    placement = MyPlan.planned_placement(item["placement"], iid)
                    new["placement"] = placement
                    if placement is not None and placement != old.get("placement"):
                        changed_placements.append(placement["anchorItemId"])
                # Preserve historical questions verbatim from the saved card.
                # A current or offline client cannot add a question or send a reply.
                items.append(new | {"operatorNote": note})
            # segments_back requires one intact template block in its original section.
            block = [items[j]["id"] for j in locked_at]
            if block != inherited.get(sid, []) or locked_at and locked_at[-1] - locked_at[0] + 1 != len(block):
                raise web.HTTPConflict(text="Change template cards in the template.")
            segment = original | {"id": sid, "name": MyPlan.planned_text(seg, original, "name", fallback="Section"), "items": items}
            # PICs can set the Stage timer. All other output settings stay with the booth.
            proposed_media = seg.get("media", {})
            if not isinstance(proposed_media, dict):
                raise web.HTTPBadRequest()
            if "stageTimerSeconds" in proposed_media:
                media = original.get("media", {}).copy()
                seconds = MyPlan.planned_value(proposed_media, media, "stageTimerSeconds", 86400)
                if seconds == 0:
                    raise web.HTTPBadRequest(text="Set the Stage timer for at least one second.")
                if seconds != media.get("stageTimerSeconds") and snapshot.get("planProtocol", 0) < 56:
                    raise web.HTTPConflict(text="Update myPresenter at the booth to set the Stage timer.")
                if seconds is None:
                    media.pop("stageTimerSeconds", None)
                else:
                    media["stageTimerSeconds"] = seconds
                if media:
                    segment["media"] = media
                else:
                    segment.pop("media", None)
            segments.append(segment)
        if any(anchor not in seen_items for anchor in changed_placements):
            raise web.HTTPBadRequest(text="Reference card missing. Select another card.")
        if any(ids and sid not in seen_segments for sid, ids in inherited.items()):
            raise web.HTTPConflict(text="Change template cards in the template.")
        result = current | {"id": document_id, "revision": revision,
                            "name": MyPlan.planned_text(source, current, "name", fallback="Service"), "segments": segments}
        if kind == "editRundown":
            result["date"] = MyPlan.planned_text(source, current, "date", 10)
            for key in ("startMinute", "targetEndMinute"):
                value = MyPlan.planned_value(source, current, key, 1439)
                if value is not None or key in source:
                    result[key] = value
            if "deleteRequestedBy" in source:
                result["deleteRequestedBy"] = MyPlan.planned_text(source, current, "deleteRequestedBy")
        return base | {"replace": result}

    @staticmethod
    def copy_document(kind, document_id, options, source):
        def fresh(category, identifier):
            return str(uuid5(NAMESPACE_URL, f"myplan/{document_id}/{category}/{identifier}"))

        segments = source.get("segments", [])
        item_ids = {item["id"]: fresh("item", item["id"]) for segment in segments for item in segment.get("items", [])}
        copied_segments = []
        for segment in segments:
            cards = []
            for item in segment.get("items", []):
                card = {key: value for key, value in item.items() if key not in ("level", "clarification", "placement")}
                card["id"] = item_ids[item["id"]]
                placement = item.get("placement") or {}
                anchor = item_ids.get(placement.get("anchorItemId"))
                if anchor:
                    card["placement"] = placement | {"anchorItemId": anchor}
                cards.append(card)
            copied_segments.append({key: value for key, value in segment.items() if key not in ("fromTemplate", "items")}
                                   | {"id": fresh("segment", segment["id"]), "items": cards})
        result = {"id": document_id, "name": MyPlan.planned_text(options, {}, "name", fallback=source.get("name", "")),
                  "revision": "0", "segments": copied_segments}
        if kind == "editRundown":
            result["date"] = MyPlan.planned_text(options, {}, "date", 10)
            for key in ("startMinute", "targetEndMinute"):
                value = MyPlan.planned_value(options, {}, key, 1439)
                if value is not None:
                    result[key] = value
        return result

    async def lyrics(self, request):
        account = self.account(self.identity(request))
        booth = request.match_info["id"]
        row = self.paired(booth, account)
        data = await object_body(request)
        screen_text(data)
        songs = {}
        # A configured server worker owns preparation and review. An online
        # PC, its Live state and its connection must not change the result.
        if self.gateway.lyrics_core or not row["online"]:
            response = await self.gateway.review_lyrics(account, data)
            if response.status != 200:
                return response
            review = json.loads(response.text)
            review["sharedReview"] = True
        else:
            # Standalone gateways without a worker can still use a real booth.
            self.gateway.spend(f"lyrics:{account}", 30, 600)
            action, field = self.gateway.lyric_action(data)
            if "proposeSong" in action:
                action["proposeSong"]["reuseWithItemOrder"] = True

            def prepare(snapshot):
                if "proposeSong" in action:
                    songs.update((p["id"], p.get("name", "")) for p in snapshot.get("presentations", [])
                                 if p.get("library") in ("Song", "SING"))
                return action
            result, _ = await self.gateway.plan_exchange(booth, self.gateway.client(request), prepare, limit=40)
            if result.get("error", {}).get("message") == "Lyric rules are still loading.":
                raise web.HTTPServiceUnavailable(text="The booth has no spelling rules. Ask the operator to check the myPresenter installation.")
            if "error" in result:
                return json_response(result["error"], 422)
            review = self.gateway.checked_lyrics(result[field])
        if "draft" not in data and review.get("presentation", {}).get("id"):
            if self.library:
                cached = self.library.cached(booth) if review.get("sharedReview") else {}
                songs.update((p["id"], p["name"]) for p in self.library.queue.include(booth, cached)["presentations"]
                             if p.get("library") in ("Song", "SING"))
                if review.get("sharedReview") and not data.get("linesPerSlide"):
                    reuse = self.library.match_song(booth, review["presentation"], data.get("title", ""), songs)
                    if reuse:
                        return json_response(reuse)
            song = review["presentation"]["id"]
            if song in songs:
                return json_response(review | {"fromLibrary": True})
            title = (data.get("title", "").strip() or review["presentation"].get("name", "").strip()).casefold()
            matches = [{"id": key, "name": name} for key, name in songs.items() if title and name.strip().casefold() == title]
            if matches:
                return json_response({"existingSongs": matches[:5]})
            expiry = str(int(time.time()) + 3600)
            review["preparation"] = expiry + "." + self.gateway.digest("song", f"{account}:{booth}:{song}", expiry)
        return json_response(review)

    @staticmethod
    def duplicate_song(doc, presentations):
        title = doc["name"].strip().casefold()
        return any(p["id"] != doc["id"] and p.get("library") in ("Song", "SING")
                   and p.get("name", "").strip().casefold() == title for p in presentations)

    async def booth_lyrics(self, request, booth, song, source):
        """Bind a review to both the pending edit and the exact current booth document."""
        try:
            result, _ = await self.gateway.plan_exchange(booth, self.gateway.client(request), {"getPresentation": {"id": song}})
        except web.HTTPServiceUnavailable:
            return None
        doc = result.get("presentation", {}).get("presentation", {})
        if (doc.get("id") == song and doc.get("library") in ("Song", "SING") and self.can_edit_lyrics(booth, doc)):
            return doc, self.gateway.digest("merge-lyrics", source, self.fingerprint(doc))
        return None

    async def song(self, request):
        account = self.account(self.identity(request))
        booth = request.match_info["id"]
        row = self.paired(booth, account)
        stored = pending = epoch = None
        base = ""
        queue = self.library.queue
        if request.method in ("GET", "PUT"):
            song = request.match_info.get("song", "")
            if not KEY.fullmatch(song):
                raise web.HTTPBadRequest()
            pending = queue.get(booth, song)
            if pending:
                stored = {"presentation": json.loads(pending["doc"]), "revision": pending["token"]}
                epoch, base = "queued-" + pending["token"], pending["base"]
            elif not row["online"]:
                stored, epoch, base = self.library.song(booth, song)
            else:
                response, epoch = await self.gateway.plan_exchange(booth, self.gateway.client(request), {"getPresentation": {"id": song}})
                stored = response.get("presentation")
                if stored:
                    base = self.fingerprint(stored["presentation"])
            if not stored or stored.get("presentation", {}).get("library") not in ("Song", "SING"):
                raise web.HTTPNotFound()
            editable = self.can_edit_lyrics(booth, stored["presentation"])
            source = self.gateway.digest("song-source", f"{account}:{booth}:{song}", epoch if pending else base)
            comparison = None
            if (pending and pending["issue"] == "changed" and row["online"] and not self.speakers.live(booth)
                    and request.method == "GET"):
                comparison = await self.booth_lyrics(request, booth, song, source)
            if request.method == "GET":
                # Both online and cached editors get the same lyric fields. A protobuf
                # response can omit empty slide elements, text, names and section lists.
                conflict = {"comparison": {"presentation": queue.words(comparison[0]), "proof": comparison[1]}} if comparison else {}
                protected = self.protected_slide_ids(stored["presentation"])
                if protected:
                    stored["protectedSlideIds"] = protected
                return json_response(stored | conflict | {"presentation": queue.words(stored["presentation"]),
                                               "editable": editable, "epoch": epoch, "source": source,
                                               "queued": bool(pending), "libraryIssue": pending["issue"] if pending else ""})
            if not editable:
                raise web.HTTPUnprocessableEntity(text="Use myPresenter to edit songs with custom layers.")
        data = await object_body(request)
        raw = data.get("presentation")
        screen_text(raw)
        if not isinstance(raw, dict) or not isinstance(raw.get("id"), str) or not KEY.fullmatch(raw["id"]):
            raise web.HTTPBadRequest()
        if "mergeSource" in data and (not pending or pending["issue"] != "changed" or data.get("useBooth")):
            raise web.HTTPConflict(text="The library version changed. Copy your lyrics before reopening the song.")
        if data.get("useBooth") and (not pending or pending["issue"] != "changed"):
            raise web.HTTPConflict(text="The library version changed. Copy your lyrics before reopening the song.")
        if stored:
            revision = str(data.get("baseRevision", ""))
            current_revision = str(stored["revision"])
            # A restart resets revision numbers. Only rebase a draft if the
            # complete presentation is still the one the PIC opened.
            same_version = data.get("epoch") == epoch and revision == current_revision
            proof = data.get("source")
            same_source = isinstance(proof, str) and proof.isascii() and hmac.compare_digest(proof, source)
            if raw["id"] != song or not (same_version or same_source):
                raise web.HTTPConflict(text="The library version changed. Copy your lyrics before reopening the song.")
            if pending and pending["issue"] == "changed":
                if not same_source or queue.get(booth, song) != pending:
                    raise web.HTTPConflict(text="The library version changed. Copy your lyrics before reopening the song.")
                if data.get("useBooth") is True:
                    queue.finish(pending)
                    return json_response({"id": song})
                proof = data.get("mergeSource")
                if not isinstance(proof, str) or not proof.isascii() or not row["online"] or self.speakers.live(booth):
                    raise web.HTTPConflict(text="The library version changed. Copy your lyrics before reopening the song.")
                comparison = await self.booth_lyrics(request, booth, song, source)
                if not comparison or not hmac.compare_digest(proof, comparison[1]):
                    raise web.HTTPConflict(text="The library version changed. Copy your lyrics before reopening the song.")
                # Normal queue validation below also checks the token again before replacing it.
                stored = {"presentation": comparison[0]}
                base = self.fingerprint(comparison[0])
            if pending and pending["issue"] == "missing":
                base = ""  # Explicitly saving the removed song creates a new library item.
            revision = current_revision
        else:
            song = raw["id"]
            revision = "0"
            signature = data.get("preparation")
            if not isinstance(signature, str):
                raise web.HTTPBadRequest()
            expiry, _, supplied = signature.partition(".")
            if not re.fullmatch(r"[0-9]{10}", expiry) or int(expiry) < time.time() or not hmac.compare_digest(
                supplied, self.gateway.digest("song", f"{account}:{booth}:{song}", expiry),
            ):
                raise web.HTTPForbidden(text="Song review required. Select Refine lyrics before saving.")
        groups = raw.get("groups")
        if not isinstance(groups, list) or not groups or len(groups) > 120:
            raise web.HTTPBadRequest()
        for group in groups:
            if not isinstance(group, dict) or not isinstance(group.get("slides"), list):
                raise web.HTTPBadRequest()
            for slide in group["slides"]:
                if not isinstance(slide, dict) or not isinstance(slide.get("elements"), list) or not all(
                    isinstance(e, dict) and list(e) == ["text"] and isinstance(e["text"], dict) for e in slide["elements"]
                ):
                    raise web.HTTPBadRequest()
                if not stored and type(slide.setdefault("enabled", True)) is not bool:
                    raise web.HTTPBadRequest()
                slide.pop("actions", None)
                slide.pop("completion", None)
        doc = {k: raw[k] for k in ("id", "name", "groups", "arrangements", "selectedArrangement") if k in raw}
        if not isinstance(doc.get("name"), str) or not doc["name"].strip() or len(doc["name"]) > 200:
            raise web.HTTPBadRequest(text="Enter a song title.")
        deleted = data.get("deletedSlideIds", [])
        if not isinstance(deleted, list) or not all(isinstance(key, str) for key in deleted) or (deleted and not stored):
            raise web.HTTPBadRequest()
        original = stored["presentation"] if stored else {"library": "Song"}
        paired = any(slide.get("lyricLanguages") is not None for group in groups for slide in group["slides"])
        if stored:
            features = (self.gateway.plan_features.get(booth, ()) if row["online"]
                        else self.library.cached(booth).get("features", ()))
            self.check_lyric_edits(original, doc, allow_add="lyricStructure" in features,
                                   allow_merge="lyricMerge" in features and "lyricEdits" in features,
                                   merged_ids=data.get("mergedSlideIds"), deleted_ids=deleted,
                                   allow_delete="lyricDelete" in features and "lyricEdits" in features)
        elif paired:
            self.check_new_translations(doc)

        def update(snapshot):
            if paired and snapshot.get("planProtocol", 0) < 41:
                raise web.HTTPConflict(text="Update myPresenter at the booth to save translations.")
            check_booth(snapshot, *lyric_codes(groups))
            if not base and self.duplicate_song(doc, snapshot.get("presentations", [])):
                raise web.HTTPConflict(text="A song with this title already exists. Select it or enter a different title.")
            return self.song_update(booth, original | doc, revision, deleted_ids=deleted)
        if pending or not row["online"] or self.speakers.live(booth):
            snapshot = queue.include(booth, self.library.cached(booth))
            update(snapshot)
            queued = original | doc
            if stored and base:
                queued = queue.words(queued)
                # Keep intent through a restart and through later queued edits.
                # These private keys never travel as presentation properties.
                declared = set(original.get("_deletedSlideIds", ())) | set(deleted)
                if declared:
                    queued["_deletedSlideIds"] = sorted(declared)
                protected = self.protected_slide_ids(original)
                if protected:
                    queued["_protectedSlideIds"] = protected
            if not stored and any(p["id"] == song and not p.get("queued") for p in snapshot["presentations"]):
                raise web.HTTPConflict(text="The library version changed. Copy your lyrics before reopening the song.")
            try:
                if (not any(s["text"] for s in slides_of(queued))
                        or any(not isinstance(g.get("id"), str) or not isinstance(g.get("name", ""), str)
                               or not g.get("slides") or any(not isinstance(s.get("id"), str) for s in g["slides"])
                               for g in queued["groups"])):
                    raise web.HTTPBadRequest()
            except (AttributeError, TypeError, ValueError):
                raise web.HTTPBadRequest() from None
            return json_response(queue.save(booth, account, queued, base=base, prior=pending))
        response, _ = await self.gateway.plan_exchange(
            booth, self.gateway.client(request), update, expected_epoch=epoch,
        )
        if "error" in response:
            return json_response(response["error"], 409 if response["error"].get("code") == "ERROR_CODE_STALE_REVISION" else 422)
        return json_response(response["done"] | {"id": song})

    @staticmethod
    def check_new_translations(doc):
        """Validate a whole, newly prepared song before saving or queuing it."""
        profile = None
        for group in doc["groups"]:
            roots = set()
            for slide in group["slides"]:
                words = [e["text"].get("text", "") for e in slide["elements"]]
                pair = slide.get("lyricLanguages")
                if any(not isinstance(text, str) for text in words):
                    raise web.HTTPBadRequest()
                if not pair and not any(text.strip() for text in words):
                    continue
                if len(words) != 1 or not isinstance(pair, dict) or not isinstance(pair.get("translations"), list):
                    raise web.HTTPBadRequest(text="Enter a translation for each line.")
                translations = pair["translations"]
                if not all(isinstance(t, dict) for t in translations):
                    raise web.HTTPBadRequest()
                codes = [pair.get("source"), *(t.get("language") for t in translations)]
                limit, root = pair.get("pairsPerSlide", 0), pair.get("continuationOf", "")
                primary = pair.get("primary")
                if (type(limit) is not int or limit not in (0, 1, 2)
                        or len(codes) not in (2, 3) or not all(map(song_language, codes))
                        or len(set(codes)) != len(codes) or primary not in codes
                        or (profile and profile != (codes, primary, limit))
                        or not isinstance(root, str) or (root and (not limit or root not in roots))
                        or not isinstance(slide.get("id"), str)):
                    raise web.HTTPBadRequest(text="Check the lyrics in this section.")
                profile = (codes, primary, limit)
                if not root:
                    roots.add(slide["id"])
                lines = len(words[0].splitlines())
                if limit and lines > limit:
                    raise web.HTTPBadRequest(text="Check the lyrics in this section.")
                MyPlan.check_columns(lines, [words[0], *(t.get("text") for t in translations)])
                slide["lyricLanguages"] = {
                    "source": codes[0], "primary": primary,
                    "translations": [{"language": t["language"], "text": t["text"]} for t in translations],
                    **({"pairsPerSlide": limit} if limit else {}),
                    **({"continuationOf": root} if root else {}),
                }

    @staticmethod
    def check_columns(lines, columns):
        for text in columns:
            if (not isinstance(text, str) or not lines or len(text.encode()) > 65536
                    or len(text.splitlines()) != lines or any(not line.strip() for line in text.splitlines())):
                raise web.HTTPBadRequest(text="Enter a translation for each line.")

    @staticmethod
    def protected_slide_ids(doc):
        """Expose IDs, never the operator's notes, layers or controls."""
        protected = set(doc.get("_protectedSlideIds", []))
        for group in doc.get("groups", []):
            for page in group.get("slides", []):
                boxes = lyric_boxes(page)
                if (len(boxes) != 1 or len(page.get("elements", [])) != 1
                        or not next(iter(boxes.values())).get("text", "").strip()
                        or any(page.get(key) for key in ("notes", "label", "completion", "sourceText",
                            "pptxPhases", "pptxAlpha", "pptxTrack", "pptxAudio", "lyricLanguages"))
                        or any(not set(a).issubset({"audienceLook", "stageLayout"}) for a in page.get("actions", []))):
                    protected.add(page["id"])
        return sorted(protected)

    @staticmethod
    def merged_slide_ids(original, doc):
        # A missing cue is never implicit consent to remove it. Compare in
        # library order so stale edits and cross-part moves cannot pass.
        kept = {s.get("id") for g in doc["groups"] for s in g["slides"] if isinstance(s.get("id"), str)}
        return [p["id"] for g in original["groups"] for p in g.get("slides", []) if p["id"] not in kept]

    @staticmethod
    def merge_lyric_pages(original, doc, merged, deleted):
        """The booth rechecks styling, dependencies and references on its own copy."""
        removed = set(merged)
        if deleted and deleted.intersection(MyPlan.protected_slide_ids(original)):
            raise web.HTTPUnprocessableEntity(text="This slide has booth settings or references. Remove it in myPresenter.")
        incoming = {g.get("id"): g for g in doc["groups"] if isinstance(g.get("id"), str)}
        def words(slide):
            boxes = lyric_boxes(slide)
            if len(boxes) == 1 and not slide.get("lyricLanguages"):
                text = next(iter(boxes.values())).get("text", "")
                if isinstance(text, str) and text.strip():
                    return text
            return ""

        groups = []
        for group in original["groups"]:
            target = incoming.get(group["id"], {})
            pages = {s.get("id"): s for s in target.get("slides", []) if isinstance(s.get("id"), str)}
            keep = []
            for page in group.get("slides", []):
                if page["id"] in deleted:
                    if not any(words(pages.get(s["id"], {})) for s in group.get("slides", [])):
                        raise web.HTTPConflict(text="Keep at least one saved slide in each song part.")
                    continue
                if page["id"] not in removed:
                    keep.append(page)
                    continue
                left = keep[-1] if keep else {}
                result = words(pages.get(left.get("id"), {}))
                if (not words(left) or not words(page) or result == words(left)
                        or sum(bool(line.strip()) for line in result.splitlines()) < 2
                        or bool(page.get("enabled")) != bool(left.get("enabled"))
                        or any(page.get(k) for k in ("notes", "label", "completion", "sourceText", "pptxPhases",
                                                     "pptxAlpha", "pptxTrack", "pptxAudio"))
                        or any(not e.get("text") for e in page.get("elements", []))
                        or any(not set(a).issubset({"audienceLook", "stageLayout"}) or a not in left.get("actions", [])
                               for a in page.get("actions", []))):
                    raise web.HTTPUnprocessableEntity(text="This slide has booth settings or references. Merge it in myPresenter.")
            groups.append(group | {"slides": keep})
        return original | {"groups": groups}

    @staticmethod
    def align_lyric_additions(original, doc):
        """Insert text-only placeholders without reusing or moving any saved cue."""
        def reject():
            raise web.HTTPConflict(text="Keep the saved song sections and slides in order.")

        def additions(existing, incoming, reserved):
            pos = 0
            for item in incoming:
                ident = item.get("id")
                if pos < len(existing) and ident == existing[pos]["id"]:
                    yield existing[pos], item
                    pos += 1
                else:
                    if not isinstance(ident, str) or not KEY.fullmatch(ident) or ident in reserved:
                        reject()
                    reserved.add(ident)
                    yield None, item
            if pos != len(existing):
                reject()

        groups = original["groups"]
        group_ids = {g["id"] for g in groups}
        page_ids = {s["id"] for g in groups for s in g.get("slides", [])}
        arrangements = [a | {"groups": list(a.get("groups", []))} for a in original.get("arrangements", [])]
        order = next((a["groups"] for a in arrangements if a["id"] == original.get("selectedArrangement")), None)
        aligned = []
        for prior, group in additions(groups, doc["groups"], group_ids):
            name = group.get("name", "")
            if not isinstance(name, str) or (prior is None and not group["slides"]):
                reject()
            if prior is None:
                if not name.strip() or len(name) > 80:
                    raise web.HTTPBadRequest(text="Enter a section name.")
                if order is not None:
                    # Desktop appends new parts to the selected arrangement, not the card.
                    order.append(group["id"])
                prior = {"id": group["id"], "name": name}
            pages = []
            for old, page in additions(prior.get("slides", []), group["slides"], page_ids):
                if old is None:
                    elements = page["elements"]
                    text = elements[0]["text"].get("text") if len(elements) == 1 else None
                    if not isinstance(text, str) or not text.strip():
                        raise web.HTTPBadRequest(text="Enter lyrics for the new slide.")
                    old = {"id": page["id"], "enabled": True, "elements": [{"text": {"text": text}}]}
                    if "lyricLanguages" in page:
                        old["lyricLanguages"] = page["lyricLanguages"]
                        MyPlan.check_new_translations({"groups": [{"slides": [old]}]})
                pages.append(old)
            aligned.append(prior | {"slides": pages})
        if arrangements:
            doc["arrangements"] = arrangements
        return aligned

    @staticmethod
    def check_lyric_edits(original, doc, *, allow_add=False, allow_merge=False, merged_ids=None,
                          allow_delete=False, deleted_ids=()):
        """The booth owns existing cues, source and display roles."""
        if not original.get("groups"):
            raise web.HTTPBadRequest(text="Save the song before you add a translation.")
        def structure(song):
            return [(g.get("id"), [s.get("id") for s in g.get("slides", [])]) for g in song.get("groups", [])]

        for key in ("arrangements", "selectedArrangement"):
            doc.pop(key, None)
        missing = MyPlan.merged_slide_ids(original, doc)
        deleted = set(deleted_ids)
        merged = [key for key in missing if key not in deleted]
        if merged != ([] if merged_ids is None else merged_ids) or [key for key in missing if key in deleted] != list(deleted_ids):
            raise web.HTTPConflict(text="Keep the saved song sections and slides in order.")
        if deleted and (not allow_delete or not allow_add):
            raise web.HTTPConflict(text="Update myPresenter at the booth to remove saved slides.")
        if merged and (not allow_merge or not allow_add):
            raise web.HTTPConflict(text="Update myPresenter at the booth to save merged slides.")
        if missing:
            original = MyPlan.merge_lyric_pages(original, doc, merged, deleted)
        aligned = original["groups"]
        if missing or structure(original) != structure(doc):
            if not allow_add:
                raise web.HTTPConflict(text="Update myPresenter at the booth to add slides and sections.")
            aligned = MyPlan.align_lyric_additions(original, doc)
        profile = None
        unpaired = False
        for saved, edited in zip(aligned, doc["groups"]):
            name, slides = edited.get("name", ""), edited["slides"]
            edited.clear()
            edited.update(saved | {"slides": slides})
            if name != saved.get("name", ""):
                edited["name"] = name
            for before, after in zip(saved.get("slides", []), slides):
                previous = before.get("lyricLanguages") or {}
                pair = after.get("lyricLanguages")
                elements = after["elements"]
                boxes = lyric_boxes(before)
                if len(elements) != len(boxes):
                    raise web.HTTPBadRequest(text="Change text boxes in myPresenter.")
                words = [element["text"].get("text", "") for element in elements]
                if any(not isinstance(text, str) or len(text.encode()) > 65536 for text in words):
                    raise web.HTTPBadRequest(text="Check the lyrics in this section.")
                # Rebuild from booth settings, even for songs in one language.
                after.clear()
                restored = list(before.get("elements", []))
                for index, text in zip(boxes, words):
                    if text != boxes[index].get("text", ""):
                        restored[index] = {"text": boxes[index] | {"text": text}}
                after.update(before | {"elements": restored})
                if not previous and pair is None:
                    unpaired |= any(text.strip() for text in words)
                    continue
                if not isinstance(pair, dict) or not isinstance(pair.get("translations"), list):
                    raise web.HTTPBadRequest(text="Keep the translations for each line.")
                codes = [pair.get("source")]
                for column in pair["translations"]:
                    if not isinstance(column, dict):
                        raise web.HTTPBadRequest()
                    codes.append(column.get("language"))
                known = [t["language"] for t in previous.get("translations", [])]
                if (len(codes) not in (2, 3) or not all(map(song_language, codes))
                        or len(set(codes)) != len(codes) or not set(known).issubset(codes[1:])
                        or pair.get("primary") != previous.get("primary", codes[0])
                        or previous.get("source", codes[0]) != codes[0]
                        or any(pair.get(key) != previous.get(key) for key in ("continuationOf", "pairsPerSlide"))):
                    raise web.HTTPBadRequest(text="Keep the display languages and slide breaks from myPresenter.")
                if len(elements) != 1:
                    raise web.HTTPBadRequest(text="Use myPresenter to translate songs with multiple text boxes.")
                current = (codes, pair["primary"], pair.get("pairsPerSlide", 0))
                if profile and current != profile:
                    raise web.HTTPBadRequest(text="Keep the display languages and slide breaks from myPresenter.")
                profile = current
                source = next(iter(boxes.values())).get("text", "") if previous else words[0]
                lines = len(source.splitlines())
                columns = [words[0], *(t.get("text") for t in pair["translations"])]
                MyPlan.check_columns(lines, columns)
                after["lyricLanguages"] = previous | {
                    "source": codes[0], "primary": pair["primary"],
                    "translations": [{"language": code, "text": text}
                                     for code, text in zip(codes[1:], columns[1:])],
                }
        if profile and unpaired:
            raise web.HTTPBadRequest(text="Enter a translation for each line.")

    @staticmethod
    def text_only(doc):
        return not doc.get("deck") and all(
            not slide.get("actions") and not slide.get("completion")
            and all(list(element) == ["text"] for element in slide.get("elements", []))
            for group in doc.get("groups", []) for slide in group.get("slides", [])
        )

    def can_edit_lyrics(self, booth, doc):
        if self.text_only(doc):
            return True
        return ("lyricEdits" in self.gateway.plan_features.get(booth, ()) and not doc.get("deck")
                and any(lyric_boxes(s) for g in doc.get("groups", []) for s in g.get("slides", [])))

    def song_update(self, booth, doc, revision, *, deleted_ids=()):
        # Older booths apply a full replacement. Never send them a partial
        # document when a song contains automation or media.
        if str(revision) != "0" and "lyricEdits" in self.gateway.plan_features.get(booth, ()):
            doc = self.library.queue.words(doc)
        elif not self.text_only(doc):
            raise web.HTTPUnprocessableEntity(text="Use myPresenter to edit songs with custom layers.")
        edit = {"id": doc["id"], "baseRevision": str(revision), "ops": [{"replace": doc}]}
        if deleted_ids:
            edit["deletedSlideIds"] = list(deleted_ids)
        return {"editPresentation": edit}

    def active_root(self):
        """Pin a response to one export, even if the link changes mid-request."""
        try:
            root = self.web_root.resolve(strict=True)
            if (root / "index.html").is_file() and (root / "_expo").is_dir() and (root / "myplan-sw.js").is_file():
                return root
        except (OSError, RuntimeError):
            pass
        # A missing or partially copied release is not an instruction to
        # serve an older editor or to retire a working offline cache.
        raise web.HTTPServiceUnavailable(text="myPlan is offline. Try again later.")

    async def asset(self, request):
        self.check(request)
        root = self.active_root()
        name = request.match_info.get("asset")
        if name and any(not part or part.startswith(".") or "\\" in part for part in name.split("/")):
            raise web.HTTPNotFound()
        document = (root / (name or "index.html")).resolve()
        if not document.is_relative_to(root) or document.suffix not in (
            ".html", ".js", ".css", ".woff2", ".woff", ".ttf", ".png", ".svg", ".ico", ".webp", ".jpg",
        ):
            raise web.HTTPNotFound()
        if not document.is_file():
            if name:
                raise web.HTTPNotFound()
            raise web.HTTPServiceUnavailable(text="myPlan is offline. Try again later.")
        # React Native Web generates styles at runtime. Scripts remain same-origin.
        csp = "default-src 'self'; img-src 'self' https://files.flow.gkbj.org"
        csp += " data: blob:; style-src 'self' 'unsafe-inline'; font-src 'self' data:"
        if self.web_diagnostics:
            csp += "; connect-src 'self' " + self.web_diagnostics
        csp += "; object-src 'none'; base-uri 'none'; frame-ancestors 'none'"
        response = web.FileResponse(document, headers={
            "Cache-Control": "public, max-age=31536000, immutable" if name and name not in ("favicon.ico", "privacy.html") else "no-cache",
            "Content-Security-Policy": csp,
            "X-Content-Type-Options": "nosniff",
            "X-Robots-Tag": "noindex",
            "Referrer-Policy": "no-referrer",
        })
        if document.suffix in (".css", ".js"):
            # FileResponse sets Vary on compressed files. Include the identity
            # response too, so a cache cannot pin the uncompressed variant.
            response.headers["Vary"] = "Accept-Encoding"
        if document.suffix in (".woff", ".woff2", ".ttf"):
            response.content_type = "font/" + document.suffix[1:]
        return response

    async def web_worker(self, request):
        self.check(request)
        headers = {"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
                   "Content-Security-Policy": "default-src 'self'; object-src 'none'"}
        root = self.active_root()
        target = (root / "myplan-sw.js").resolve()
        if target.parent != root or not target.is_file():
            raise web.HTTPNotFound()
        return web.FileResponse(target, headers=headers)

    def routes(self, app):
        self.gateway.plan_notifications = True
        app.cleanup_ctx.append(self.http_context)
        self.assets.routes(app)
        self.originals.routes(app)
        self.speakers.routes(app)
        app.cleanup_ctx.append(self.rehearsal.context)
        app.router.add_post("/plan/api/booths/{id}/documents/{doc}/transition", self.rehearsal.acknowledge)
        app.router.add_post("/plan/api/booths/{id}/documents/{doc}/rehearse", self.rehearsal.retry)
        app.router.add_get("/agent/plan-canva/{id}/{key}", self.canva.download)
        self.preparation.routes(app)
        app.cleanup_ctx.append(self.sync_context)
        app.router.add_get("/", self.asset)
        app.router.add_get("/myplan-sw.js", self.web_worker)
        for route in ("rundowns", "templates", "account", "admin"):
            app.router.add_get("/" + route, self.asset)
        app.router.add_get(r"/{asset:(?:_expo|assets)/.+|favicon\.ico|privacy\.html}", self.asset)
        app.router.add_post("/plan/api/otp/{stage:send|verify|select}", self.sign_in)
        self.safety.register(app)
        app.router.add_get("/plan/api/me", self.me)
        app.router.add_delete("/plan/api/me", self.me)
        for method in ("GET", "POST", "DELETE"):
            app.router.add_route(method, ADMIN_PATH + "/session", self.admin_session)
        app.router.add_get("/plan/api/admin/members", self.assignment)
        app.router.add_put("/plan/api/admin/members/{id}", self.assignment)
        app.router.add_delete("/plan/api/admin/members/{id}", self.assignment)
        app.router.add_options("/plan/api/admin/members", self.assignment)
        app.router.add_options("/plan/api/admin/members/{id}", self.assignment)
        app.router.add_get("/plan/api/booths", self.booths)
        app.router.add_post("/plan/api/booths", self.booths)
        app.router.add_patch("/plan/api/booths/{id}", self.booths)
        app.router.add_get("/plan/api/booths/{id}/plans", self.plans)
        app.router.add_post("/plan/api/booths/{id}/plans", self.plans)
        app.router.add_delete("/plan/api/booths/{id}/rundowns/{doc}", self.delete_rundown)
        app.router.add_post("/plan/api/booths/{id}/plans/compare", self.compare_draft)
        app.router.add_get("/plan/api/booths/{id}/events", self.watch)
        app.router.add_delete("/plan/api/booths/{id}/pending/{kind}/{document}", self.pending)
        app.router.add_post("/plan/api/booths/{id}/pending/{kind}/{document}", self.pending)
        app.router.add_post("/plan/api/booths/{id}/lyrics", self.lyrics)
        app.router.add_post("/plan/api/booths/{id}/songs", self.song)
        app.router.add_get("/plan/api/booths/{id}/songs/{song}", self.song)
        app.router.add_put("/plan/api/booths/{id}/songs/{song}", self.song)
