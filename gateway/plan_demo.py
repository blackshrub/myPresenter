"""Operator-provisioned myPlan accounts for store review. No member, SMS or live booth."""

import hashlib
import hmac
import json
import re
import secrets
import time

from aiohttp import web

from plan_preparation import sections_of, slides_of

# Neither a desktop ID (uppercase alphanumeric) nor a FaithFlow member key
# can use these namespaces. Each demo account owns one saved service workspace.
PREFIX = "demo_"
MEMBER = "!" + PREFIX


def allowed(member, booth):
    if member.startswith(MEMBER):
        return booth == member[1:]
    return not booth.startswith(PREFIX)


def schema(db):
    db.execute("""CREATE TABLE IF NOT EXISTS plan_demo (
        login TEXT PRIMARY KEY, secret TEXT NOT NULL, church TEXT NOT NULL,
        slot TEXT NOT NULL, booth TEXT NOT NULL UNIQUE REFERENCES booths(id),
        UNIQUE(church, slot))""")


def seal(key, church, login, code=""):
    return hmac.new(key, f"myplan-demo\0{church}\0{login}\0{code}".encode(), hashlib.sha256).hexdigest()


def lookup(plan, normalized):
    # The numeric alias fits the existing +62 field. No range grants access.
    if not re.fullmatch(r"628000[0-9]{9}", normalized):
        return None
    login = seal(plan.gateway.key, plan.church, normalized)
    return plan.db.execute("SELECT * FROM plan_demo WHERE church=? AND login=?", (plan.church, login)).fetchone()


def verify(plan, demo, code):
    booth = demo["booth"]
    member = "!" + booth
    scope = "demo-failure:" + demo["login"]
    plan.gateway.spend(scope, 8, 3600)
    if not re.fullmatch(r"demo_[0-9a-f]{16}", booth) or not hmac.compare_digest(
            demo["secret"], seal(plan.gateway.key, plan.church, demo["login"], code)):
        raise web.HTTPForbidden()
    if not plan.db.execute("""SELECT 1 FROM plan_access a JOIN pairings p ON p.account=a.church||':'||a.member
                              JOIN booths b ON b.id=p.booth WHERE a.church=? AND a.member=? AND p.booth=?
                              AND b.enabled=1 AND b.token='' AND b.passcode=''""",
                           (plan.church, member, booth)).fetchone():
        raise web.HTTPForbidden()
    plan.db.execute("DELETE FROM limits WHERE scope=?", (scope,))
    return member


def example():
    song = {"id": "morning", "name": "Light at the Window", "library": "Song", "groups": [
        {"id": ident, "name": name, "slides": [
            {"id": ident + "-1", "enabled": True, "elements": [{"text": {"text": text}}]}]}
        for ident, name, text in [
            ("v1", "Verse 1", "Light at the window, voices in the hall\nWe bring our thanks, O Lord of all"),
            ("chorus", "Chorus", "With every breath, with every song\nWe praise the One to whom we belong"),
            ("v2", "Verse 2", "Hands at the table, room for one more\nTeach us to welcome each at the door")]]}
    segments = [
        {"id": "gather", "name": "Gathering", "items": [
            {"id": "welcome", "placeholder": "Welcome", "libraryCategory": "Teks rundown",
             "durationSeconds": 120, "operatorNote": "Leave the welcome slide up until the piano starts."},
            {"id": "praise", "libraryCategory": "Song", "durationSeconds": 240,
             "presentation": {"presentationId": song["id"], "name": song["name"],
                              "groupOrder": ["v1", "chorus", "v2", "chorus"]}},
            {"id": "prayer", "placeholder": "Opening prayer", "libraryCategory": "Liturgi",
             "liturgyText": "Give us ears to listen and hearts to serve our neighbours.", "durationSeconds": 120}]},
        {"id": "word", "name": "Scripture and message", "items": [
            {"id": "reading", "placeholder": "Luke 10:25–37", "libraryCategory": "Ayat", "durationSeconds": 180},
            {"id": "sermon", "placeholder": "Who is my neighbour?", "libraryCategory": "PPT",
             "operatorNote": "Bring up the title slide after the reading.", "durationSeconds": 1500}]},
        {"id": "sending", "name": "Sending", "items": [
            {"id": "response", "placeholder": "Prayer for the community", "libraryCategory": "Liturgi",
             "durationSeconds": 420},
            {"id": "blessing", "placeholder": "Blessing", "libraryCategory": "Teks rundown", "durationSeconds": 120}]}]
    # Leave the date open so the sample stays in Upcoming throughout review.
    service = {"id": "sunday", "name": "Sunday Worship", "revision": "1", "segments": segments,
               "startMinute": 540, "targetEndMinute": 585}
    template = {"id": "weekly", "name": "Weekly service", "revision": "1", "segments": segments}
    snapshot = {"planProtocol": 67, "planCategories": True, "epoch": secrets.token_hex(16),
                "features": ["scripture", "librarySearch", "rundownFiles", "fileRemoval",
                             "pptx", "slidePreview", "canva", "canvaPackages", "planMaterials"],
                "templates": [template], "rundowns": [service], "presentations": [
                    {"id": song["id"], "name": song["name"], "revision": "1", "library": "Song"}]}
    return snapshot, song


def provision(db, key, church, slot):
    """Run in the operator's transaction. Never accept a chosen member, number, or booth."""
    from myplan import MyPlan

    if slot not in ("apple", "google") or len(key) < 32 or not church:
        raise ValueError("Check the requested workspace and the gateway settings.")
    number = "628000" + f"{secrets.randbelow(10**9):09d}"
    code = str(1000 + secrets.randbelow(9000))
    login = seal(key, church, number)
    booth = PREFIX + secrets.token_hex(8)
    member = "!" + booth
    now = int(time.time())
    snapshot, song = example()
    preview = {"title": song["name"], "revision": "1", "slides": slides_of(song), "screens": [],
               **sections_of(song), "song": song, "base": MyPlan.fingerprint(song)}
    db.execute("INSERT INTO booths VALUES (?,'','','Hope Chapel · Demo',1,?)", (booth, now))
    db.execute("INSERT INTO plan_demo VALUES (?,?,?,?,?)", (login, seal(key, church, login, code), church, slot, booth))
    db.execute("INSERT INTO plan_access VALUES (?,?)", (church, member))
    db.execute("INSERT INTO pairings(account,booth) VALUES (?,?)", (church + ":" + member, booth))
    db.execute("INSERT INTO plan_snapshots VALUES (?,?,?)", (booth, json.dumps(snapshot), now))
    db.execute("""INSERT INTO plan_song_previews(booth,item,epoch,revision,title,preview,lyrics)
                  VALUES (?,?,?,'1',?,?,?)""", (booth, song["id"], snapshot["epoch"], song["name"],
                  json.dumps(preview), "\n".join(s["text"] for s in preview["slides"]).casefold()))
    return {"number": number[2:], "code": code}


def revoke(db, church, slot):
    demo = db.execute("SELECT booth FROM plan_demo WHERE church=? AND slot=?", (church, slot)).fetchone()
    if not demo:
        raise ValueError("No active demo in this slot.")
    booth = demo[0]
    if not re.fullmatch(r"demo_[0-9a-f]{16}", booth):
        raise ValueError("Unexpected demo booth.")
    # Retain a tombstone so a retired alias never dispatches a real OTP.
    db.execute("UPDATE plan_demo SET secret='', slot=? WHERE booth=?", (booth, booth))
    db.execute("DELETE FROM plan_access WHERE church=? AND member=?", (church, "!" + booth))
    db.execute("DELETE FROM pairings WHERE booth=?", (booth,))
    db.execute("UPDATE booths SET enabled=0 WHERE id=?", (booth,))
