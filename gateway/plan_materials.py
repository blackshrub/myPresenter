"""myPlan edits the same presentation occurrences as the booth.

Only accept positions, opaque shelf keys and versioned attachment IDs. Resolve
paths, animation steps, card IDs, and presentation ranges from the booth.
"""
from copy import deepcopy
import hmac
import json
import re
from uuid import uuid4

from aiohttp import web
from access import object_body
from plan_safety import screen_text


def check(ok, message="Check the selected card and try again."):
    if not ok:
        raise web.HTTPUnprocessableEntity(text=message)


def stale():
    raise web.HTTPConflict(text="The rundown or slides changed. Open the latest version.")


def editable(card):
    return card.get("level") not in ("ITEM_LEVEL_TEMPLATE", 1)


def page_number(slide, index):
    ident = slide.get("id", "")
    elements = slide.get("elements", [])
    is_pptx = (ident.startswith(("deck-", "plan-deck-")) and elements and
               elements[0].get("image", {}).get("name") == "PowerPoint")
    label = slide.get("label", "")
    if (ident.startswith("canva-") or is_pptx) and re.fullmatch(r"[1-9]\d{0,4}(?:\.[1-9]\d{0,4})?", label):
        return int(label.split(".")[0])
    return index + 1


def saved_card(plan, snapshot, kind, data):
    doc = plan.document(snapshot, kind, data.get("doc"))
    if not doc or doc.get("archived") or str(doc.get("revision", "0")) != data.get("revision"):
        stale()
    for segment in doc.get("segments", []):
        for at, card in enumerate(segment.get("items", [])):
            if card["id"] == data.get("item"):
                check(editable(card), "Open the template to change this card.")
                return doc, segment, at
    stale()


def is_clip(card):
    media = card.get("media", {})
    return media.get("standalone") and re.search(r"\.(mp4|mov|m4v|avi|wmv|mkv|webm|mpg|mpeg)$",
                                                media.get("path", ""), re.I)


def occurrence(segment, at):
    items = segment["items"]
    sequence = items[at].get("sequenceId")

    def belongs(item):
        return (sequence and item.get("sequenceId") == sequence and editable(item)
                and (is_clip(item) or item.get("presentation", {}).get("presentationId")))

    start, end = at, at + 1
    while start and belongs(items[start - 1]):
        start -= 1
    while end < len(items) and belongs(items[end]):
        end += 1
    cards = items[start:end]
    parts = [card for card in cards if "presentation" in card]
    check(parts and all(card.get("libraryCategory") in (None, "", "PPT") for card in parts),
          "Select a presentation or a video in that presentation.")
    source = parts[0]["presentation"]["presentationId"]
    check(all(card["presentation"]["presentationId"] == source for card in parts))
    return start, cards, parts, source


def pieces_for(doc, cards):
    authored = [s for group in doc.get("groups", []) for s in group.get("slides", [])]
    lookup = {s.get("id"): i for i, s in enumerate(authored)}
    check(0 < len(authored) == len(lookup) <= 10000 and all(lookup), "Check the slide IDs at the booth.")
    groups = {g["id"]: [s["id"] for s in g.get("slides", [])] for g in doc["groups"]}
    pieces, natural, seen = [], [], set()
    for item in cards:
        if "media" in item:
            pieces.append({"clip": item})
            continue
        link = item["presentation"]
        order = [g for g in link.get("groupOrder", []) if g in groups]
        if not order:
            arrangements = {a["id"]: a.get("groups", []) for a in doc.get("arrangements", [])}
            order = arrangements.get(link.get("arrangement"), arrangements.get(doc.get("selectedArrangement"), groups))
        base = [s for group in order for s in groups.get(group, [])]
        check(base and (not natural or natural == base) and len(set(base)) == len(base),
              "Check the presentation order at the booth.")
        natural = base
        bounds = link.get("slideRange", {})
        check(not bounds.get("verses"))
        rank = {key: i for i, key in enumerate(bounds.get("slideOrder", []))}
        ids = sorted(base, key=lambda key: rank.get(key, len(rank))) if rank else base
        left = bounds.get("firstSlideId", ids[0])
        right = bounds.get("lastSlideId", ids[-1])
        if left not in ids or right not in ids or ids.index(left) > ids.index(right):
            stale()
        previous = None
        for key in ids[ids.index(left):ids.index(right) + 1]:
            if key in seen:
                stale()
            seen.add(key)
            index = lookup[key]
            slide = authored[index]
            page = page_number(slide, index)
            if previous != page:
                pieces.append({"ids": [], "page": page, "index": index, "enabled": False})
            previous = page
            pieces[-1]["ids"].append(key)
            if slide.get("enabled"):
                pieces[-1].update(enabled=True, index=index)
    return natural, pieces


def compose(parts, natural, pieces):
    ids = [key for p in pieces for key in p.get("ids", [])]
    first = natural.index(ids[0])
    custom = natural[first:first + len(ids)] != ids
    sequence = (parts[0].get("sequenceId") or str(uuid4())) if any("clip" in p for p in pieces) else None
    total = sum(p.get("durationSeconds", 0) for p in parts)
    timed = any("durationSeconds" in p for p in parts)
    result = []
    part = index = count = 0
    while index < len(pieces):
        if "clip" in pieces[index]:
            result.append(pieces[index]["clip"] | {"sequenceId": sequence})
            index += 1
            continue
        start = count
        playable = False
        while index < len(pieces) and "clip" not in pieces[index]:
            playable |= pieces[index]["enabled"]
            count += len(pieces[index]["ids"])
            index += 1
        check(playable, "Each part of the presentation needs a visible slide.")
        item = deepcopy(parts[part]) if part < len(parts) else {
            "id": str(uuid4()), "libraryCategory": "PPT", "presentation": deepcopy(parts[0]["presentation"])}
        part += 1
        item["libraryCategory"] = "PPT"
        item.pop("sequenceId", None)
        if sequence:
            item["sequenceId"] = sequence
        link = item["presentation"]
        link.pop("slideRange", None)
        bounds = {"slideOrder": ids} if custom else {}
        if start or not custom and first:
            bounds["firstSlideId"] = ids[start]
        if count < len(ids) or (len(ids) if custom else first + count) < len(natural):
            bounds["lastSlideId"] = ids[count - 1]
        if bounds:
            link["slideRange"] = bounds
        if timed:
            item["durationSeconds"] = total * count // len(ids) - total * start // len(ids)
        result.append(item)
    return result


def media_card(asset, advance=True):
    duration = {"durationSeconds":asset["seconds"]} if 0 < (asset.get("seconds") or 0) <= 86400 else {}
    return {"id": asset.get("placedId") or str(uuid4()), "libraryCategory": "Media", **duration, "media": {
        "name": asset["name"], "path": asset["path"], "standalone": True,
        "playback": {"onEnd": "MEDIA_END_NEXT" if advance else "MEDIA_END_HOLD"}}}


def update_order(data, pieces, asset=None):
    action, at, to = data["action"], data.get("from"), data.get("to")
    if action == "insert":
        check(asset is not None and type(to) is int and 0 <= to <= len(pieces))
        check(type(data.get("advance")) is bool)
        pieces.insert(to, {"clip": media_card(asset, data["advance"])})
        return
    check(type(at) is int and 0 <= at < len(pieces))
    if action == "move":
        check(type(to) is int and 0 <= to < len(pieces))
        pieces.insert(to, pieces.pop(at))
        return
    check("clip" in pieces[at])
    if action == "remove":
        pieces.pop(at)
    else:
        check(action == "advance" and type(data.get("advance")) is bool)
        playback = pieces[at]["clip"]["media"].setdefault("playback", {})
        playback["onEnd"] = "MEDIA_END_NEXT" if data["advance"] else "MEDIA_END_HOLD"


def safe_pieces(pieces):
    for piece in pieces:
        if "clip" not in piece:
            yield {key: piece[key] for key in ("index", "page", "enabled")}
        else:
            item = piece["clip"]
            media = item["media"]
            yield {"clip": item["id"], "name": item.get("planningTitle") or media.get("name") or "Video",
                   "advance": media.get("playback", {}).get("onEnd") in ("MEDIA_END_NEXT", 2)}


async def replace_slides(plan, booth, client, data, automatic=False):
    """Prepare off air. Recheck both presentation versions and the rundown before one commit."""
    from slide_order import match_pages, revised
    gateway, speakers = plan.gateway, plan.speakers
    code = speakers.alias(booth, [data["doc"], data["item"]])
    target = data.get("target")
    choices = data.get("choices", {})
    check(code and isinstance(target, str) and target and isinstance(choices, dict))

    def guard():
        row = plan.db.execute("SELECT * FROM plan_speakers WHERE code=?", (code,)).fetchone()
        if (not row or speakers.locked(row) or speakers.source(code)[0] != target
                or plan.db.execute("SELECT 1 FROM plan_pending WHERE booth=? AND document=?",
                                   (booth, data["doc"])).fetchone()):
            stale()
        return row

    guest = guard()
    snapshot, epoch = await gateway.plan_exchange(booth, client, expected_epoch=data.get("epoch"))
    if automatic:
        d = plan.document(snapshot, "editRundown", data["doc"])
        if not d:
            stale()
        data["revision"] = str(d.get("revision", "0"))
    doc, segment, at = saved_card(plan, snapshot, "editRundown", data)
    start, cards, parts, old = occurrence(segment, at)
    if parts[0]["id"] != data["item"] or old == target or old != data.get("previous"):
        stale()
    old_keys = speakers.old_pages(code, old)
    if automatic and not old_keys:
        stale()
    if doc.get("archived") or any(not editable(c) for c in cards):
        stale()

    async def load(deck):
        result, _ = await gateway.plan_exchange(booth, client, {"getPresentation":{"id":deck}}, expected_epoch=epoch)
        source = result.get("presentation", {})
        pres = source.get("presentation", {})
        check(pres.get("id") == deck, "Wait for the presentation to reach the booth.")
        return pres, str(source.get("revision", 0))

    previous, revision = await load(old)
    base, pieces = pieces_for(previous, cards)
    if sum(len(p.get("ids", ())) for p in pieces) != len(base):
        if automatic:
            stale()
        raise web.HTTPUnprocessableEntity(text="This card uses only part of the slides. Check the range in myPresenter first.")
    versions = speakers.source(code)[1]
    keys = speakers.fingerprints(versions)
    check(keys, "Wait for the new slides to finish checking.")
    files = [f for f in speakers.files(code) if f["after_page"] is None]
    if guest["canva"]:
        package = plan.db.execute("SELECT name FROM plan_canva WHERE booth=? AND id=?", (booth, target)).fetchone()
        check(package)
        title = package[0]
        builds = plan.rehearsal.report(target).get("builds") or [[False] for _ in keys]
        natural, fresh = [], []
        for n, steps in enumerate(builds, 1):
            ids = [f"{target}-s{len(natural)+i+1}" for i in range(len(steps))]
            fresh.append({"page":n, "index":len(natural), "ids":ids, "enabled":True})
            natural.extend(ids)
        new_revision = None
    else:
        check(files and all((f["confirmed"] or 0) > 0 for f in files), "Waiting for the booth to receive the new slides.")
        if not any(p["id"] == target for p in snapshot.get("presentations", [])):
            args = {"card":{"documentId":doc["id"], "itemId":data["item"]}}
            if files[0]["mime"].startswith("image/"):
                args.update(imageSlides=[{"id":f["id"],"version":f["blob"]} for f in files],
                            imageTitle=previous.get("name", "")[:160] or "Slides")
            else:
                args.update(attachmentId=files[0]["id"], version=files[0]["blob"])
            guard()
            response, _ = await gateway.plan_call(booth, client, {"importPlanAttachment":args},
                                                  expected_epoch=epoch, limit=310)
            check(response.get("deckImported", {}).get("presentationId") == target,
                  "The booth could not prepare this version. Check the files and try again.")
        new, new_revision = await load(target)
        title = new["name"]
        natural, fresh = pieces_for(new, [{"presentation":{"presentationId":target}}])
    check(len(keys) == len(fresh), "Check the slide count at the booth.")
    matches = match_pages(old_keys, keys)
    try:
        order, missing = revised(pieces, fresh, matches, choices)
    except ValueError as exc:
        raise web.HTTPUnprocessableEntity(text=str(exc))
    if missing:
        # Keep all neighbours visible in the picker. Highlight identical
        # candidates without selecting one on the operator's behalf.
        anchors = {}
        page = None
        for piece in pieces:
            if "page" in piece:
                page = piece["page"]
            elif page and page <= len(old_keys):
                anchors[piece["clip"]["id"]] = old_keys[page-1]
        for clip in missing:
            key = anchors.get(clip["id"])
            if key:
                clip["candidates"] = [p["page"] for p in fresh
                                      if p["enabled"] and keys[p["page"]-1] == key]
        return {"root":data["item"], "resolve":missing, "deck":target, "deckRevision":new_revision,
                "tiles":list(safe_pieces(fresh)), "title":title}
    for part in parts:
        link = part["presentation"]
        part["presentation"] = {k: link[k] for k in ("displayOverride", "displayPresetId", "backgroundPath", "timing") if k in link}
        part["presentation"].update(presentationId=target, name=title)
    segment["items"][start:start+len(cards)] = compose(parts, natural, order)
    check(sum(len(s.get("items", [])) for s in doc["segments"]) <= 1200)
    check(len(json.dumps(doc).encode()) <= 1024 * 1024, "The rundown is too large.")

    def commit(latest):
        guard()
        saved_card(plan, latest, "editRundown", data)
        available = {p["id"]:str(p.get("revision", 0)) for p in latest.get("presentations", [])}
        if available.get(old) != revision or (new_revision is not None and available.get(target) != new_revision):
            stale()
        return {"editRundown":{"id":doc["id"],"baseRevision":data["revision"],"replace":doc}}

    saved, _ = await gateway.plan_exchange(booth, client, commit, expected_epoch=epoch)
    if not saved.get("done", {}).get("revision"):
        stale()
    doc = saved.get("committed", doc)
    doc["revision"] = str(saved["done"]["revision"])
    with plan.db:
        plan.db.execute("DELETE FROM plan_revisions WHERE code=? AND target=?", (code, target))
    speakers.acknowledge(booth, doc)
    return {"document":doc,"root":data["item"]}


def select_files(card, selected, available):
    category = card.get("libraryCategory")
    check(isinstance(selected, list) and 1 <= len(selected) <= 100)
    files = {f["id"]: f for f in available}
    chosen = []
    for row in selected:
        check(isinstance(row, dict) and isinstance(row.get("id"), str))
        candidate = files.get(row["id"])
        check(candidate and candidate["version"] == row.get("version"),
              "Wait for the booth to receive the current file version.")
        chosen.append(candidate)
    check(len(set(f["id"] for f in chosen)) == len(chosen))
    args = {}
    images = all(f["mime"] in ("image/png", "image/jpeg", "image/webp") for f in chosen)
    file = chosen[0]
    if category == "PPT" and images:
        args.update(imageSlides=[{"id": f["id"], "version": f["version"]} for f in chosen],
                    imageTitle=card["placeholder"].strip()[:160] or "Slides")
    else:
        check(len(chosen) == 1)
        check((category == "PPT" and file["mime"] in ("application/pdf",
               "application/vnd.openxmlformats-officedocument.presentationml.presentation"))
              or (category == "Media" and (images or file["mime"] == "video/mp4")),
              "Use a presentation card for documents. Use a media card for a video.")
        args.update(attachmentId=file["id"], version=file["version"])
    return chosen, args, images


def media_shelf(gateway, booth, result):
    check("mediaShelf" in result, "The booth media library is unavailable.")
    return {gateway.digest("shelf", booth, a["path"]): a
            for a in result["mediaShelf"].get("assets", []) if a.get("path") and not a.get("missing")
            and (a.get("foreground") or not a.get("background"))}


def public_shelf(assets):
    return [{"key": key, "name": a["name"], "video": bool(a.get("video"))}
            for key, a in assets.items()]


async def materials(prep, request):
    plan, gateway = prep.plan, prep.gateway
    data = await object_body(request.clone(client_max_size=2 * 1024 * 1024))
    action, epoch, kind = data.get("action"), data.get("epoch"), data.get("kind")
    check(kind in ("editRundown", "editTemplate") and isinstance(epoch, str) and epoch)
    queued = action in ("queue", "cancel")
    account, booth, client = prep.context(request, "planMaterials", saved=queued)
    if action != "view":
        plan.check_live(booth, kind, data.get("doc"))
        screen_text(data)
    if action == "revision":
        check(kind == "editRundown" and isinstance(data.get("doc"), str) and isinstance(data.get("item"), str))
        result = await replace_slides(plan, booth, client, data)
        if result.get("resolve"):
            result["screens"] = prep.screens(booth, (await gateway.plan_exchange(booth,client))[0])
        return web.json_response(result, headers={"Cache-Control":"no-store"})
    if queued:
        return plan.placements.change(booth, account, data)
    check(action in ("view", "move", "insert", "remove", "advance", "attach", "assign", "undo"))
    check(isinstance(data.get("doc"), str) and isinstance(data.get("item"), str))
    if plan.db.execute("SELECT 1 FROM plan_pending WHERE booth=? AND document=? AND kind=? AND account=?",
                       (booth, data["doc"], kind, account)).fetchone():
        raise web.HTTPConflict(text="Wait for the previous transfer to finish.")

    def guard():
        plan.paired(booth, plan.account(plan.identity(request)))
        plan.check_live(booth, kind, data["doc"])
        if action in ("assign", "attach") and plan.db.execute("""
                SELECT 1 FROM plan_placements WHERE booth=? AND kind=? AND document=? AND item=? AND issue=''
                """, (booth, kind, data["doc"], data["item"])).fetchone():
            raise web.HTTPConflict(text="Cancel the selection before choosing another file.")

    guard()
    return await apply_materials(plan, account, booth, client, data, guard)


async def apply_materials(plan, account, booth, client, data, guard, *, placement=None, snapshot=None):
    action, epoch, kind = data["action"], data["epoch"], data["kind"]
    gateway = plan.gateway

    async def call(body=None):
        return (await gateway.plan_exchange(booth, client, body, expected_epoch=epoch))[0]

    snapshot = snapshot or await call()
    doc, segment, at = saved_card(plan, snapshot, kind, data)
    card = segment["items"][at]
    if placement:
        guard()
        if card.get("libraryCategory") != placement["category"] or "placeholder" not in card:
            stale()
    original = json.dumps(doc, separators=(",", ":"))
    result = {}
    root = card["id"]
    deck = None
    revision = None

    preparing = []
    image_deck = None
    media_source = None

    def attachments():
        return {file["id"]: file for file in plan.assets.shelf(booth)
                if file["document"] == doc["id"] and file["item"] == data["item"] and file.get("arrived")}

    def videos():
        return {gateway.digest("plan-video", booth, f["id"] + ":" + f["version"]): f
                for f in attachments().values() if f["mime"] == "video/mp4"}

    async def prepare(files, args):
        preparing.extend((f["id"], f["version"]) for f in files)
        gateway.spend(f"prepare-attachment:{account}", 30, 600)
        args["card"] = {"documentId": doc["id"], "itemId": data["item"]}
        response, _ = await gateway.plan_call(booth, client, {"importPlanAttachment": args},
                                              expected_epoch=epoch, limit=310)
        if placement and response.get("error", {}).get("message") == "Another attachment is being prepared":
            raise web.HTTPServiceUnavailable()
        return response

    def signature(value, rev, previous):
        scope = json.dumps([booth, account, kind, doc["id"], epoch, str(rev), previous])
        return gateway.digest("presentation-edit", scope, value)

    async def shelf():
        result = await call({"listMedia": {}})
        return media_shelf(gateway, booth, result)

    if action == "undo":
        restore = data.get("restore")
        check(isinstance(restore, dict))
        value, proof = restore.get("content"), restore.get("proof")
        check(isinstance(value, str) and isinstance(proof, str) and proof.isascii() and
              isinstance(restore.get("previous"), str) and
              hmac.compare_digest(proof, signature(value, doc["revision"], restore["previous"])), "This change can no longer be undone.")
        doc = json.loads(value)
        doc["revision"] = data["revision"]
        if not any(item["id"] == root for group in doc["segments"] for item in group.get("items", [])):
            root = restore.get("previous")
    elif action in ("attach", "assign"):
        category = card.get("libraryCategory")
        check("placeholder" in card and category in ("PPT", "Media"), "Select an empty presentation or media card.")
        if action == "assign":
            check(category == "Media" and isinstance(data.get("key"), str))
            asset = (await shelf()).get(data["key"])
            check(asset, "Select an available picture or video.")
            card["media"] = {"name": asset["name"], "path": asset["path"], "standalone": True}
        else:
            chosen, args, images = select_files(card, data.get("files"), attachments().values())
            file = chosen[0]
            response = await prepare(chosen, args)
            title = file["name"].rsplit(".", 1)[0]
            if category == "PPT":
                source = response.get("deckImported", {}).get("presentationId")
                check(source, "The booth could not prepare the slides. Check the files and try again.")
                if images and source.startswith("images-"):
                    image_deck = (booth, source, json.dumps([f["version"] for f in chosen]))
                card["presentation"] = {"presentationId": source, "name": args.get("imageTitle", title)}
            else:
                path = response.get("done", {}).get("id")
                check(path, "The booth could not prepare the file. Check it and try again.")
                card["media"] = {"name": title, "path": path, "standalone": True}
                media_source = (file["version"], gateway.digest("plan-media", booth, path))
        card["planningTitle"] = card.pop("placeholder")[:160]
    elif action == "view" and "placeholder" in card and card.get("libraryCategory") == "Media":
        result["assets"] = public_shelf(await shelf())
    else:
        start, cards, parts, deck = occurrence(segment, at)
        root = parts[0]["id"]
        check(any(p["id"] == deck and p.get("library") == "PPT" for p in snapshot.get("presentations", [])),
              "Wait for the presentation to reach the booth.")
        source = (await call({"getPresentation": {"id": deck}})).get("presentation", {})
        revision = str(source.get("revision", 0))
        presentation = source.get("presentation", {})
        if presentation.get("id") != deck or (action != "view" and
                (data.get("deckRevision") != revision or data.get("deck") != deck)):
            stale()
        base, pieces = pieces_for(presentation, cards)
        if action == "view":
            # A speaker's position suggestion belongs to this exact MP4 version.
            suggestions = dict(plan.db.execute("""SELECT f.version, f.after_page FROM plan_speaker_files f
                JOIN plan_speakers s ON s.code=f.code WHERE s.booth=? AND s.document=? AND s.item=?
                AND f.after_page IS NOT NULL""", (booth, doc["id"], data["item"])).fetchall())
            code = plan.speakers.alias(booth, [doc["id"], data["item"]])
            if code and plan.speakers.source(code)[0] not in ("", deck):
                suggestions.clear()
            placed = {c["id"] for c in cards}
            reference = {r[0] for r in plan.db.execute("SELECT version FROM plan_clip_choices WHERE reference=1")}
            assets = [{"key": key, "name": file["name"], "video": True, "attached": True,
                       "after": suggestions.get(file["version"]) if file["version"] not in reference else None}
                      for key, file in videos().items() if f'myplan-{file["id"]}-{file["version"]}' not in placed]
            assets.extend({"key": key, "name": a["name"], "video": True}
                          for key, a in (await shelf()).items() if a.get("video"))
            result.update(title=presentation["name"], screens=plan.preparation.screens(booth, snapshot), assets=assets)
        else:
            asset = None
            if action == "insert":
                check(isinstance(data.get("key"), str))
                file = videos().get(data["key"])
                if file:
                    check(type(data.get("to")) is int and 0 <= data["to"] <= len(pieces)
                          and type(data.get("advance")) is bool)
                    response = await prepare([file], {"attachmentId": file["id"], "version": file["version"]})
                    path = response.get("done", {}).get("id")
                    check(path, "The booth could not prepare this video.")
                    placed = f'myplan-{file["id"]}-{file["version"]}'
                    check(not any(c["id"] == placed for s in doc["segments"] for c in s.get("items", [])),
                          "This video is already in the presentation. Drag it to change its position.")
                    asset = {"name": file["name"].rsplit(".", 1)[0], "path": path, "placedId":placed,
                             "seconds":plan.rehearsal.report(file["version"]).get("seconds")}
                else:
                    asset = (await shelf()).get(data["key"])
                    check(asset and asset.get("video"), "Select an available video.")
            update_order(data, pieces, asset)
            segment["items"][start:start + len(cards)] = compose(parts, base, pieces)
            check(sum(len(s.get("items", [])) for s in doc["segments"]) <= 1200)
        result.update(deck=deck, deckRevision=revision, tiles=list(safe_pieces(pieces)))

    if action != "view":
        def commit(latest):
            guard()
            if placement:
                plan.placements.committing.add(placement["token"])
            saved_card(plan, latest, kind, data)
            if preparing:
                current = attachments()
                if any(current.get(ident, {}).get("version") != version for ident, version in preparing):
                    stale()
            if deck and not any(p["id"] == deck and str(p.get("revision", 0)) == revision
                                for p in latest.get("presentations", [])):
                stale()
            return {kind: {"id": doc["id"], "baseRevision": data["revision"], "replace": doc}}

        check(len(json.dumps(doc, ensure_ascii=False).encode()) <= 1024 * 1024, "The rundown is too large.")
        # Record the verified source before the booth write. A lost ACK must
        # not lose the mapping. Usage still requires the actual saved card.
        if media_source:
            with plan.db:
                # The file can be replaced while the booth acknowledges the edit.
                plan.db.execute("""INSERT OR REPLACE INTO plan_media_sources
                    SELECT blob,? FROM plan_assets WHERE blob=? AND booth=?""",
                    (media_source[1], media_source[0], booth))
        if image_deck:
            with plan.db:
                plan.db.execute("INSERT OR REPLACE INTO plan_image_decks VALUES (?,?,?)", image_deck)
        if placement:
            plan.placements.prepared(placement, card)
        saved = await call(commit)
        if saved.get("error", {}).get("code") == "ERROR_CODE_STALE_REVISION":
            stale()
        done = saved.get("done", {})
        check(done.get("revision"), "The booth did not save the order. Check if the presentation is live.")
        doc = saved.get("committed", doc)
        doc["revision"] = str(done["revision"])
        if kind == "editRundown":
            plan.speakers.acknowledge(booth, doc)
        result.update(document=doc)
        if action != "undo" and not placement:
            result.update(restore={"content": original, "proof": signature(original, doc["revision"], data["item"]),
                                   "previous": data["item"]})
    result["root"] = root
    return web.json_response(result, headers={"Cache-Control": "no-store"})
