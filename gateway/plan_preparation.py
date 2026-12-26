"""Prepare text for the PIC. The booth fits the final Bible slides to its outputs."""

import asyncio
import base64
import secrets
import hmac
import re
import time

from aiohttp import web

from access import object_body
from plan_languages import song_language
from plan_materials import materials, page_number


def reply(value):
    return web.json_response(value, headers={"Cache-Control": "no-store"})


def field(data, key, limit=160):
    raw = data.get(key)
    if not isinstance(raw, str) or not raw.strip() or len(raw) > limit or not raw.isprintable():
        raise web.HTTPBadRequest(text="Check the search text.")
    return raw.strip()


def lyric_rows(pair, source):
    """Mirror the booth's main-language order and display punctuation for print and text previews."""
    columns = [(pair["source"], source.splitlines())]
    columns.extend((t["language"], t["text"].splitlines()) for t in pair["translations"])
    primary = next((i for i, (code, _) in enumerate(columns) if code == pair["primary"]), 0)
    columns[0], columns[primary] = columns[primary], columns[0]
    rows = []
    for group in zip(*(lines for _, lines in columns), strict=True):
        for index, value in enumerate(group):
            word = value.strip()
            wrapped = word.startswith("(") and word.endswith(")") or word.startswith("（") and word.endswith("）")
            rows.append(word if not index or wrapped else f"({word})")
    return rows


def lyric_boxes(slide):
    """Keep the original indices for merging PIC edits back into the booth's text boxes."""
    boxes = {i: e["text"] for i, e in enumerate(slide.get("elements", []))
             if isinstance(e.get("text"), dict) and e["text"].get("name") != "@fixed-text"}
    if slide.get("lyricLanguages"):
        # Like Slide::validate_languages, skip empty placeholders around the one source.
        return {i: box for i, box in boxes.items() if box.get("text", "").strip()}
    return boxes


def slides_of(doc):
    """Do not send local paths, notes, automation, or the live state to the browser."""
    output = []
    for group in doc.get("groups", []):
        for slide in group.get("slides", []):
            if doc.get("library") in ("Song", "SING") or slide.get("lyricLanguages"):
                parts = [box.get("text", "") for box in lyric_boxes(slide).values()]
            else:
                parts = [e["text"].get("text", "") for e in slide.get("elements", []) if isinstance(e.get("text"), dict)]
            if slide.get("lyricLanguages") and parts:
                parts = lyric_rows(slide["lyricLanguages"], parts[0])
            if not any(parts):
                parts = slide.get("sourceText", {}).get("paragraphs", [])
            row = {"section": group.get("name", ""), "text": "\n".join(parts).strip()}
            boxes = [e.get("text", {}) for e in slide.get("elements", [])]
            if doc.get("bibleReference") and [box.get("name") for box in boxes] == [
                    "Scripture verse", "Scripture reference"]:
                row.update(verse=boxes[0].get("text", ""), reference=boxes[1].get("text", ""))
            # Proto3 omits false. Keep the authored index for ranges and
            # image requests, even when playback skips this particular slide.
            if not slide.get("enabled"):
                row["enabled"] = False
            if doc.get("library") == "PPT":
                row.update(page=page_number(slide, len(output)), enabled=bool(slide.get("enabled")))
            output.append(row)
    return output


def sections_of(doc):
    """Map the authored slide indices to sections, including repeated song sections."""
    groups = []
    start = 0
    for index, group in enumerate(doc.get("groups", [])):
        count = len(group.get("slides", []))
        groups.append({"id": group.get("id", ""), "name": group.get("name") or f"Section {index + 1}",
                       "start": start, "count": count})
        start += count
    return {"groups": groups, "slideIds": [slide.get("id", "") for group in doc.get("groups", [])
                                          for slide in group.get("slides", [])],
            "selectedArrangement": doc.get("selectedArrangement", ""),
            "arrangements": [{"id": a.get("id", ""), "groups": a.get("groups", []),
                              **({"name": a["name"]} if "name" in a else {})}
                             for a in doc.get("arrangements", [])]}


def bibles_loading(result):
    # A newly connected core accepts API calls before its Bible loader finishes.
    error = result.get("error", {})
    return (error.get("code") in ("ERROR_CODE_REJECTED", 6)
            and error.get("message") == "the Bibles are still loading")


def passage_args(data):
    parts = data.get("slideParts", 0)
    numbers = data.get("verseNumbers", True)
    if type(parts) is not int or parts not in (0, 2, 3) or not isinstance(numbers, bool):
        raise web.HTTPBadRequest()
    return {"bible": field(data, "bible", 16), "library": "Ayat", "reference": field(data, "query"),
            "fitOutputs": True, "translationInReference": True, "verseNumbers": numbers, "slideParts": parts}


def public_canva_link(link):
    if not isinstance(link, str) or len(link) > 2048 or not re.fullmatch(r"https://(?:canva\.link/[A-Za-z0-9_-]{1,128}|www\.canva\.com/design/"
                        r"[A-Za-z0-9_-]{1,128}/[A-Za-z0-9_-]{1,128}/view)/?(?:[?#][^\\\s]*)?", link):
        raise web.HTTPBadRequest(text="In Canva, select Share → Public view link → Copy link. "
                                     "An ‘Anyone with the link’ collaboration link cannot be used.")


class Preparation:
    def __init__(self, plan):
        self.plan = plan
        self.gateway = plan.gateway
        self.canva_jobs = {}
        self.canva_progress = {}

    def context(self, request, feature=None, *, saved=False):
        account = self.plan.account(self.plan.identity(request))
        booth = request.match_info["id"]
        row = self.plan.paired(booth, account)
        if not row["online"]:
            if saved:
                self.gateway.spend(f"prepare:{account}", 120, 60)
                return account, booth, None
            raise web.HTTPConflict(text="Connect the booth to use this option.")
        if feature and feature not in self.gateway.plan_features.get(booth, ()):
            raise web.HTTPConflict(text="Update myPresenter at the booth to use this option.")
        self.gateway.spend(f"prepare:{account}", 120, 60)
        return account, booth, self.gateway.client(request)

    async def edit_materials(self, request):
        return await materials(self, request)

    async def canva(self, request):
        booth = request.match_info["id"]
        agent = request.path.startswith("/agent/")
        if agent:
            device = self.gateway.booth(booth)
            if not device or not device["enabled"] or not self.gateway.agent_ok(request, device):
                raise web.HTTPNotFound()
            account, online = "booth-" + booth, True
        else:
            account = self.plan.account(self.plan.identity(request))
            online = self.plan.paired(booth, account)["online"]
        server = self.plan.canva and self.plan.canva.available(booth, online)
        client = self.gateway.client(request)
        key = (booth, account)
        ticket, task = self.canva_jobs.get(key, (None, None))
        if request.method == "GET":
            if request.match_info["ticket"] != ticket:
                raise web.HTTPNotFound(text="Check the booth library before preparing the link again.")
            if not task.done():
                return reply({"pending": ticket, **self.canva_progress.get(ticket, {})})
            return reply(task.result())

        payload = await object_body(request)
        media = agent or payload.get("media") is True
        if media:
            if not self.plan.canva or not self.plan.canva.media_enabled:
                raise web.HTTPServiceUnavailable(text="Canva media preparation is unavailable.")
            server = True
        if not server:
            self.context(request, "canva")
        link = field(payload, "url", 2048)
        # The same Rust worker validates the redirect and every public slide
        # whether it runs on the server or the paired booth.
        public_canva_link(link)
        if any(b == booth and not t.done() for (b, _), (_, t) in self.canva_jobs.items()):
            raise web.HTTPConflict(text="Another Canva presentation is being prepared. Try again shortly.")
        self.gateway.spend(f"canva-import:{account}", 12, 600)
        ticket = secrets.token_urlsafe(24)
        if server:
            progress = self.canva_progress[ticket] = {}
            task = asyncio.create_task(self.plan.canva.prepare(booth, link, progress, media=media))
        else:
            task = asyncio.create_task(self.prepare_canva(booth, client, link))
        self.canva_jobs[key] = ticket, task

        def forget():
            self.canva_progress.pop(ticket, None)
            if self.canva_jobs.get(key) == (ticket, task):
                self.canva_jobs.pop(key)

        asyncio.get_running_loop().call_later(900, forget)
        return reply({"pending": ticket})

    async def prepare_canva(self, booth, client, link):
        try:
            response, _ = await self.gateway.plan_call(
                booth, client, {"importDeck": {"library": "PPT", "canvaUrl": link}}, expected_epoch=None, limit=310)
        except (web.HTTPException, ConnectionError, TimeoutError):
            return {"error": "The booth did not confirm the import. Check the library before trying again."}
        result = response.get("deckImported", {})
        pages, ident = result.get("canvaPages", 0), result.get("presentationId", "")
        if not pages or not ident.startswith("canva-"):
            if response.get("error", {}).get("message") == "Canva: link":
                return {"error": "This link is not a public view link. In Canva, select Share → Public view link → Copy link."}
            return {"error": "The booth could not verify every slide. Check the public view link and media in Canva."}
        deck = result.get("deck", {})
        return {"presentation": {"id": ident, "library": "PPT", "name": deck.get("file", "Canva")[:160],
                                 "revision": str(result.get("revision", 0))},
                "pages": pages, "clips": result.get("canvaClips", 0), "review": deck.get("reviewPages", [])}

    async def close(self, _):
        tasks = [t for _, t in self.canva_jobs.values()]
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)

    async def search(self, request):
        _, booth, client = self.context(request, "librarySearch", saved=True)
        query = field(await object_body(request), "query")
        if client is None:
            return reply(self.plan.library.search(booth, query))
        result, _ = await self.gateway.plan_exchange(booth, client, {"searchLibrary": {"query": query, "limit": 80}})
        if "libraryHits" not in result:
            raise web.HTTPServiceUnavailable(text="The booth could not search the library. Try again.")
        hits = [{"id": hit["id"], "line": hit.get("line", "")[:240], "slides": hit.get("slides", 0)}
                for hit in result["libraryHits"].get("hits", []) if hit.get("id")]
        return reply(self.plan.library.queue.search(booth, query, hits))

    async def preview(self, request):
        _, booth, client = self.context(request, saved=True)
        ident = field(request.match_info, "item", 96)
        queue = self.plan.library.queue
        if queued := queue.get(booth, ident):
            return reply(queue.preview(queued))
        if client is None:
            return reply(self.plan.library.preview(booth, ident))
        screens = []

        def read(snapshot):
            if not any(item.get("id") == ident for item in snapshot.get("presentations", [])):
                raise web.HTTPNotFound(text="Presentation missing from the library. Select another presentation.")
            screens.extend(self.screens(booth, snapshot))
            return {"getPresentation": {"id": ident}}

        result, _ = await self.gateway.plan_exchange(booth, client, read)
        doc = result.get("presentation", {}).get("presentation", {})
        if doc.get("id") != ident:
            raise web.HTTPNotFound(text="Presentation missing from the library. Select another presentation.")
        return reply({"title": doc.get("name", ""), "slides": slides_of(doc), "screens": screens,
                      "revision": str(result["presentation"].get("revision", 0)), **sections_of(doc)})

    def screens(self, booth, snapshot):
        if "slidePreview" not in self.gateway.plan_features.get(booth, ()):
            return []
        return [{"id": s["id"], "name": s.get("name") or "Screen", "width": s["width"], "height": s["height"]}
                for s in snapshot.get("screens", []) if s.get("id") and not s.get("stage")
                and s.get("width", 0) > 0 and s.get("height", 0) > 0]

    def signature(self, booth, account, args, expires):
        identity = self.plan.fingerprint(args)
        return self.gateway.digest("scripture", f"{booth}:{account}:{identity}", expires)

    def verify_passage(self, booth, account, args, data):
        expires, _, proof = field(data, "preparation", 160).partition(".")
        if (not re.fullmatch("[0-9]{1,12}", expires) or int(expires) < time.time()
                or not proof.isascii() or not hmac.compare_digest(self.signature(booth, account, args, expires), proof)):
            raise web.HTTPConflict(text="Search for the passage again to refresh the preview.")

    async def preview_slide(self, request):
        account, booth, client = self.context(request, "slidePreview")
        data = await object_body(request)
        index = data.get("index")
        if type(index) is not int or not 0 <= index < 10000:
            raise web.HTTPBadRequest(text="Select a slide.")
        args = {"index": index, "screen": field(data, "screen", 128)}
        if "lyric" in data:
            if "lyricPreview" not in self.gateway.plan_features.get(booth, ()):
                raise web.HTTPConflict(text="Update myPresenter at the booth to use this option.")
            data = dict(data)
            lyric = data.pop("lyric")
            if not isinstance(lyric, dict) or set(lyric) - {"words", "languages"}:
                raise web.HTTPBadRequest()
            words = lyric.get("words")
            if (not isinstance(words, list) or not 1 <= len(words) <= 128
                    or any(not isinstance(s, str) or len(s.encode()) > 65536 for s in words)):
                raise web.HTTPBadRequest()
            if "languages" in lyric:
                pair = lyric["languages"]
                if (not isinstance(pair, dict) or set(pair) != {"source", "primary", "translations"}
                        or len(words) != 1 or not isinstance(pair["translations"], list)
                        or not 1 <= len(pair["translations"]) <= 2
                        or any(not isinstance(c, dict) or set(c) != {"language", "text"} for c in pair["translations"])):
                    raise web.HTTPBadRequest()
                codes = [pair["source"], *(c["language"] for c in pair["translations"])]
                if (not all(map(song_language, codes))
                        or len(set(codes)) != len(codes) or pair["primary"] not in codes):
                    raise web.HTTPBadRequest()
                self.plan.check_columns(len(words[0].splitlines()), [*words, *(c["text"] for c in pair["translations"])])
            args["lyric"] = lyric
        if "lyric" in args and set(data) == {"index", "screen"} and index == 0:
            pass  # A new song uses a single temporary slide in the local house style.
        elif "lyric" not in args and set(data) == {"index", "screen", "passage"}:
            passage = data["passage"]
            if (not isinstance(passage, dict) or
                    set(passage) != {"query", "bible", "slideParts", "verseNumbers", "preparation"}):
                raise web.HTTPBadRequest()
            bible = passage_args(passage)
            self.verify_passage(booth, account, bible, passage)
            args["passage"] = bible | {"preview": True}
        elif set(data) - {"card"} == {"index", "screen", "presentation", "revision"}:
            if "card" in data:
                key = data["card"]
                if (not isinstance(key, dict) or set(key) != {"documentId", "itemId", "revision"}
                        or "cardPreview" not in self.gateway.plan_features.get(booth, ())):
                    raise web.HTTPBadRequest()
                args["card"] = {name: field(key, name, 128) for name in key}
            args["presentation"] = field(data, "presentation", 96)
            args["revision"] = field(data, "revision", 20)
            if not re.fullmatch("[0-9]+", args["revision"]):
                raise web.HTTPBadRequest()
        else:
            raise web.HTTPBadRequest()
        self.gateway.spend(f"slide:{account}", 60, 60)

        def select(snapshot):
            if not any(s["id"] == args["screen"] for s in self.screens(booth, snapshot)):
                raise web.HTTPConflict(text="The output changed. Reopen the preview.")
            if "presentation" in args:
                item = next((p for p in snapshot.get("presentations", []) if p.get("id") == args["presentation"]), None)
                if "lyric" in args and (not item or item.get("library") not in ("Song", "SING")):
                    raise web.HTTPConflict(text="The presentation changed. Reopen the preview.")
                if not item or str(item.get("revision", 0)) != args["revision"]:
                    raise web.HTTPConflict(text="The presentation changed. Reopen the preview.")
            if key := args.get("card"):
                if not any(card["id"] == key["itemId"] and
                           card.get("presentation", {}).get("presentationId") == args["presentation"]
                           for collection in ("rundowns", "templates") for doc in snapshot.get(collection, [])
                           if doc["id"] == key["documentId"] and doc.get("revision") == key["revision"]
                           for segment in doc.get("segments", []) for card in segment.get("items", [])):
                    raise web.HTTPConflict(text="The presentation changed. Reopen the preview.")
            return {"previewSlide": args}

        result, _ = await self.gateway.plan_exchange(booth, client, select, limit=24)
        picture = result.get("outputPicture", {})
        encoded = picture.get("png", "")
        if result.get("error", {}).get("message") == "The library item changed. Open the preview again.":
            raise web.HTTPConflict(text="The presentation changed. Reopen the preview.")
        try:
            png = base64.b64decode(encoded, validate=True) if isinstance(encoded, str) and len(encoded) <= 8_000_000 else b""
        except ValueError:
            png = b""
        if not png.startswith(b"\x89PNG\r\n\x1a\n"):
            raise web.HTTPUnprocessableEntity(text="myPresenter could not show this slide. Check the slide at the booth.")
        warnings = [key for key in ("textTooLarge", "missingFonts", "mediaMissing") if picture.get(key)]
        return web.Response(body=png, content_type="image/png",
                            headers={"Cache-Control": "no-store", "X-Slide-Warnings": ",".join(warnings)})

    async def bible_call(self, booth, client, action):
        if client is None:
            return await self.gateway.preparation_call(action)
        result, _ = await self.gateway.plan_exchange(booth, client, action, limit=24)
        empty = "listBibles" in action and "bibles" in result and not result["bibles"].get("bibles")
        if self.gateway.lyrics_core and (empty or bibles_loading(result)):
            return await self.gateway.preparation_call(action)
        return result

    async def bibles(self, request):
        _, booth, client = self.context(request, "scripture", saved=True)
        result = await self.bible_call(booth, client, {"listBibles": {}})
        return reply(result.get("bibles", {}).get("bibles", []))

    async def scripture(self, request):
        account, booth, client = self.context(request, "scripture", saved=True)
        data = await object_body(request)
        args = passage_args(data)
        query, bible = args["reference"], args["bible"]
        save = data.get("save") is True
        if not save and not any(c.isdigit() for c in query):
            result = await self.bible_call(booth, client, {
                "searchScripture": {"bible": bible, "query": query, "limit": 20},
            })
            if "scriptureHits" not in result:
                raise web.HTTPUnprocessableEntity(text="Check the translation and the search words.")
            return reply({"hits": result["scriptureHits"].get("hits", [])})

        if save:
            self.verify_passage(booth, account, args, data)
            self.gateway.spend(f"passage:{account}", 40, 600)
        else:
            result = await self.bible_call(booth, client, {
                "lookupScripture": {"bible": bible, "reference": query},
            })
            passage = result.get("scripture")
            if not passage or not passage.get("verses"):
                raise web.HTTPUnprocessableEntity(text="Check the book, chapter, and verse in this translation.")
            if len(passage["verses"]) > 200:
                raise web.HTTPUnprocessableEntity(text="Select a passage with 200 verses or fewer.")

        seen, screens = [], []

        def prepare(snapshot):
            screens.extend(self.screens(booth, snapshot))
            seen.extend(p for p in snapshot.get("presentations", []) if p.get("library") == "Ayat")
            return {"makeScripture": args | {"preview": not save}}

        queued = client is None or (save and bool(self.plan.speakers.live(booth)))
        if not queued:
            result, _ = await self.gateway.plan_exchange(booth, client, prepare, limit=24)
            if self.gateway.lyrics_core and bibles_loading(result):
                screens.clear()
                queued, client = True, None
        if queued:
            result = await self.bible_call(booth, client, {"makeScripture": args | {"preview": True}})
        doc = result.get("presentation", {}).get("presentation", {})
        if not doc.get("id") or doc.get("library") != "Ayat":
            raise web.HTTPUnprocessableEntity(text="myPresenter could not prepare the slides. Check the passage and the translation.")
        if queued:
            # Book aliases and different punctuation for the same passage share one pending item.
            identity = args | {"reference": doc["bibleReference"]}
            doc["id"] = "passage-" + self.plan.fingerprint(identity)
            queue = self.plan.library.queue
            existing = queue.get(booth, doc["id"])
        if save:
            if queued:
                if existing and not existing["issue"]:
                    return reply(queue.summary(existing, doc))
                return reply(queue.save(booth, account, doc, passage=args, prior=existing))
            return reply({"id": doc["id"], "name": doc["name"], "library": "Ayat"})
        slides = slides_of(doc)
        expires = str(int(time.time()) + 3600)
        preview = {"title": f"{passage['label']} ({bible})", "slides": slides, "screens": screens,
                   "preparation": expires + "." + self.signature(booth, account, args, expires)}
        if queued:
            if existing and not existing["issue"]:
                preview["existing"] = queue.summary(existing, doc)
            return reply(preview)
        # Reuse only an exact match. Two passages can have the same first verse.
        candidates = [p for p in seen if p.get("name") == doc.get("name")]
        for entry in candidates[:3]:
            existing, _ = await self.gateway.plan_exchange(booth, client, {"getPresentation": {"id": entry["id"]}})
            other = existing.get("presentation", {}).get("presentation", {})
            if (other.get("library") == "Ayat" and other.get("bibleReference") == doc.get("bibleReference")
                    and slides_of(other) == slides):
                preview["existing"] = {"id": entry["id"], "name": entry["name"], "library": "Ayat"}
                break
        return reply(preview)

    async def check_files(self, request):
        _, booth, client = self.context(request, "rundownFiles")
        doc_id = field(request.match_info, "doc", 96)
        revision = field(await object_body(request), "revision", 24)
        items = []
        sections = set()

        def check(snapshot):
            doc = self.plan.document(snapshot, "editRundown", doc_id)
            if not doc or doc.get("archived"):
                raise web.HTTPNotFound(text="Open a saved rundown to check its files.")
            if str(doc.get("revision", 0)) != revision:
                raise web.HTTPConflict(text="The rundown changed. Load the latest version before you check the files.")
            for segment in doc.get("segments", []):
                sections.add(segment["id"])
                items.extend(i["id"] for i in segment.get("items", []))
            return {"checkRundownFiles": {"playlistId": doc_id, "background": True}}

        result, _ = await self.gateway.plan_exchange(booth, client, check, limit=25)
        report = result.get("playlistCheck", {})
        if report.get("playlistId") != doc_id:
            raise web.HTTPServiceUnavailable(text="File check incomplete. Try again.")
        if str(report.get("revision", 0)) != revision:
            raise web.HTTPConflict(text="The rundown changed. Load the latest version before you check the files.")
        issues = []
        for finding in report.get("findings", []):
            index = finding.get("item", 0)
            section = finding.get("segmentId")
            item = items[index] if not section and 0 <= index < len(items) else None
            filename = re.split(r"[/\\]", finding.get("text", ""))[-1][:200]
            issues.append({"item": item, "section": section if section in sections else None,
                           "file": filename, "kind": finding.get("kind", "")})
        return reply({"revision": revision, "checkedAt": int(time.time()), "issues": issues})

    def routes(self, app):
        prefix = "/plan/api/booths/{id}/"
        app.router.add_post(prefix + "materials", self.edit_materials)
        app.router.add_post("/agent/canva-preview/{id}", self.canva)
        app.router.add_get("/agent/canva-preview/{id}/{ticket}", self.canva)
        app.router.add_post(prefix + "canva", self.canva)
        app.router.add_get(prefix + "canva/{ticket}", self.canva)
        app.on_cleanup.append(self.close)
        app.router.add_post(prefix + "library/search", self.search)
        app.router.add_get(prefix + "library/{item}/preview", self.preview)
        app.router.add_post(prefix + "preview-slide", self.preview_slide)
        app.router.add_get(prefix + "bibles", self.bibles)
        app.router.add_post(prefix + "scripture", self.scripture)
        app.router.add_post(prefix + "documents/{doc}/check-files", self.check_files)
