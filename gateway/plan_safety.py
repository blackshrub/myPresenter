"""myPlan team rules and private reports. Keep moderation separate from Live data."""

import re
import secrets
import time
import unicodedata

from aiohttp import web

from access import object_body

RULES = 1
# Keep the filter narrow. Scripture and sermons can discuss difficult topics.
# Filter direct threats, targeted abuse and explicit destinations, not topics.
ABUSE = re.compile(
    r"\b(?:go kill yourself|i will (?:kill|rape) you|kamu pantas mati|akan kubunuh kamu|"
    r"bunuh diri saja kamu|kamu harus mampus)\b|"
    r"\b(?:pornhub|xvideos|xnxx|xhamster)\s*\.\s*(?:com|org|net)\b"
)
BLOCKED = "Remove abusive language or explicit links before sharing."


def screen_text(value):
    """Reject a match before handing submitted text to a queue, a worker or a booth."""
    pending = [value]
    while pending:
        item = pending.pop()
        if isinstance(item, dict):
            pending.extend(item.values())
        elif isinstance(item, list):
            pending.extend(item)
        elif isinstance(item, str):
            words = unicodedata.normalize("NFKC", item).casefold()
            if ABUSE.search(" ".join(words.translate(INVISIBLE).split())):
                raise web.HTTPUnprocessableEntity(text=BLOCKED)


INVISIBLE = dict.fromkeys(map(ord, "\u200b\u200c\u200d\u2060\ufeff"))


def field(data, name, limit, *, required=False):
    raw = data.get(name, "")
    if not isinstance(raw, str) or len(raw) > limit:
        raise web.HTTPBadRequest()
    value = " ".join(raw.split())
    if (required and not value) or any(unicodedata.category(c) in ("Cc", "Cs") for c in value):
        raise web.HTTPBadRequest()
    return value


class Safety:
    def __init__(self, plan):
        self.plan = plan
        self.db = plan.db
        self.church = plan.church
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_guidelines (
                church TEXT NOT NULL, member TEXT NOT NULL, version INTEGER NOT NULL, accepted INTEGER NOT NULL,
                PRIMARY KEY(church, member),
                FOREIGN KEY(church, member) REFERENCES plan_access(church, member) ON DELETE CASCADE);
            CREATE TABLE IF NOT EXISTS plan_reports (
                id TEXT PRIMARY KEY, church TEXT NOT NULL, reporter TEXT NOT NULL, name TEXT NOT NULL,
                kind TEXT NOT NULL, subject TEXT NOT NULL, details TEXT NOT NULL, context TEXT NOT NULL,
                created INTEGER NOT NULL, resolved INTEGER, actor TEXT, outcome TEXT);
            CREATE INDEX IF NOT EXISTS plan_reports_inbox ON plan_reports(church, resolved, created);
        """)
        self.cleanup()

    def cleanup(self):
        with self.db:
            self.db.execute("DELETE FROM plan_reports WHERE resolved<?", (int(time.time()) - 30 * 86400,))

    def accepted(self, row):
        return self.db.execute("SELECT 1 FROM plan_guidelines WHERE church=? AND member=? AND version=?",
                               (self.church, row["member"], RULES)).fetchone() is not None

    async def accept(self, request):
        data = await object_body(request)
        row = self.plan.identity(request)
        if type(data.get("version")) is not int or data["version"] != RULES:
            raise web.HTTPBadRequest()
        with self.db:
            self.db.execute("INSERT OR REPLACE INTO plan_guidelines VALUES (?,?,?,?)",
                            (self.church, row["member"], RULES, int(time.time())))
        return self.response({})

    @staticmethod
    def response(payload):
        return web.json_response(payload, headers={"Cache-Control": "no-store"})

    async def report(self, request):
        self.plan.identity(request)
        data = await object_body(request)
        row = self.plan.identity(request)
        reporter = self.plan.scope(row)
        self.plan.gateway.spend("plan-reports:"+reporter, 12, 3600)
        kind = data.get("kind")
        if kind not in ("content", "person"):
            raise web.HTTPBadRequest()
        subject = field(data, "subject", 140, required=True)
        details = field(data, "details", 1200, required=True)
        context = field(data, "context", 300)
        # Retries for the same open concern must not create duplicate cases.
        self.cleanup()
        with self.db:
            existing = self.db.execute("""SELECT id FROM plan_reports WHERE church=? AND reporter=?
                AND kind=? AND subject=? AND details=? AND context=? AND resolved IS NULL""",
                (self.church, reporter, kind, subject, details, context)).fetchone()
            if not existing:
                self.db.execute("""INSERT INTO plan_reports
                    (id,church,reporter,name,kind,subject,details,context,created) VALUES (?,?,?,?,?,?,?,?,?)""",
                    (secrets.token_hex(12), self.church, reporter, row["name"], kind, subject,
                     details, context, int(time.time())))
        return self.response({})

    async def inbox(self, request):
        self.plan.check(request)
        token = self.plan.admin_token(request)
        data = await object_body(request) if request.method == "POST" else None
        actor = (await self.plan.superadmin(token))["id"]
        self.plan.admin_token(request)
        self.cleanup()
        if data is None:
            rows = self.db.execute("""SELECT id,name,kind,subject,details,context,created FROM plan_reports
                WHERE church=? AND resolved IS NULL ORDER BY created, rowid LIMIT 50""", (self.church,))
            return self.response([dict(r) for r in rows])
        outcome = data.get("outcome")
        if outcome not in ("acted", "dismissed"):
            raise web.HTTPBadRequest()
        with self.db:
            changed = self.db.execute("""UPDATE plan_reports SET resolved=?, actor=?, outcome=?
                WHERE church=? AND id=? AND resolved IS NULL""",
                (int(time.time()), actor, outcome, self.church, request.match_info["report"])).rowcount
            if not changed:
                raise web.HTTPNotFound()
        return self.response({})

    def register(self, app):
        app.router.add_post("/plan/api/guidelines", self.accept)
        app.router.add_post("/plan/api/reports", self.report)
        app.router.add_get("/plan/api/admin/reports", self.inbox)
        app.router.add_post("/plan/api/admin/reports/{report}", self.inbox)
