"""Off-air media checks. One low-priority process at a time, no booth commands."""
import asyncio
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
from contextlib import suppress

from plan_canva_media import manifest
from plan_assets import MIB

MAX_PAGES = 250
MISSING = "Requires the booth renderer"
FAIL = "Open the file and check it before the service."


def run(args, work, timeout=75):
    # Never pass service tokens, cookies or inherited browser settings to media tools.
    env = {k: os.environ[k] for k in ("PATH", "LANG", "LD_LIBRARY_PATH") if k in os.environ}
    env.update(HOME=str(work), TMPDIR=str(work), XDG_RUNTIME_DIR=str(work), LC_ALL="C")
    if not shutil.which(args[0]):
        raise FileNotFoundError()
    if shutil.which("prlimit"):
        args = ["prlimit", "--fsize=536870912", "--cpu=180", "--", *args]
    if shutil.which("nice"):
        args = ["nice", "-n", "10", *args]
    return subprocess.run(args, check=True, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, timeout=timeout, cwd=work, env=env).stdout


def decode(file, work, dest=None):
    base = ["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-threads", "2",
            "-filter_threads", "1", "-protocol_whitelist", "file"]
    if dest:
        run([*base, "-f", "image2pipe", "-i", file, "-frames:v", "1",
             "-vf", "scale=800:450:force_original_aspect_ratio=decrease", "-q:v", "3", dest], work, 20)
        if not 0 < dest.stat().st_size < MIB:
            raise ValueError()
    else:
        run([*base, "-f", "mov", "-i", file, "-map", "0:v:0", "-map", "0:a?", "-f", "null", "-"], work, 180)


def signature(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def check_engine(kind, pptx):
    # Increment the schema when preview or playback interpretation changes.
    tools = {"pdf":["pdftoppm"], "pptx":[pptx], "canva":["ffmpeg"]}.get(kind, ["ffmpeg"])
    def stamp(tool):
        target = tool and shutil.which(tool)
        return Path(target).stat().st_mtime_ns if target else 0
    return signature([2, kind, [stamp(t) for t in tools]])


def changes(before, after):
    # Multiple equal pages are distinct occurrences, never a set.
    same = sum((Counter(before) & Counter(after)).values())
    edited = min(len(before), len(after)) - same
    return {"added":len(after)-same-edited, "removed":len(before)-same-edited, "changed":edited,
            "kept":same, "reordered":before != after and same == len(before) == len(after)}


def inspect(path, kind, digest, work, output, pptx, progress):
    with path.open("rb") as f:
        if hashlib.file_digest(f, "sha256").hexdigest() != digest:
            raise ValueError()
    pages = clips = steps = 0
    warnings = []
    extra = {}
    playback = {}
    if kind == "canva":
        with path.open("rb") as f:
            source, groups = manifest(f)
            pages, steps = len(groups), len(source["slides"])
            extra["builds"] = []
            budget = 64 * MIB
            for number, group in enumerate(groups, 1):
                builds = []
                playback[number] = []
                for i, offset, image, thumb, movie in group:
                    f.seek(offset)
                    still = work / "still.jpg"
                    still.write_bytes(f.read(image))
                    dest = output / f"{number}-{len(builds)+1}.jpg"
                    builds.append(False)
                    decode(still, work, dest)
                    playback[number].append([image, None])
                    if movie:
                        movie_hash = hashlib.sha256()
                        f.seek(thumb, 1)
                        clip = work / "step.mov"
                        with clip.open("wb") as out:
                            while movie:
                                block = f.read(min(movie, MIB))
                                if not block:
                                    raise ValueError()
                                out.write(block)
                                movie_hash.update(block)
                                movie -= len(block)
                        playback[number][-1][1] = movie_hash.hexdigest()
                        decode(clip, work)
                        clips += 1
                        # The booth uses MJPEG/PCM. A bounded browser copy is optional.
                        if budget > 0:
                            target = dest.with_suffix(".mp4")
                            with suppress(OSError, subprocess.SubprocessError):
                                run(["ffmpeg", "-nostdin", "-v", "error", "-protocol_whitelist", "file",
                                     "-threads", "2", "-filter_threads", "1", "-f", "mov", "-i", clip,
                                     "-vf", "scale=800:-2:flags=fast_bilinear,format=yuv420p", "-threads", "2",
                                     "-c:v", "libx264", "-preset", "veryfast", "-c:a", "aac",
                                     "-movflags", "+faststart", target], work, 25)
                                budget -= target.stat().st_size
                                builds[-1] = budget >= 0
                            if not builds[-1]:
                                target.unlink(missing_ok=True)
                os.link(dest, output / f"{number}.jpg")
                extra["builds"].append(builds)
                progress(number, pages)
    elif kind == "pdf":
        info = run(["pdfinfo", path], work)
        count = re.search(rb"(?m)^Pages:\s+(\d+)", info)
        pages = int(count[1]) if count else 0
        if not 1 <= pages <= MAX_PAGES:
            raise ValueError()
        for start in range(1, pages + 1, 10):
            end = min(start+9, pages)
            run(["pdftoppm", "-scale-to", "800", "-jpeg", "-f", str(start), "-l", str(end),
                 path, work / "page"], work)
            for index in range(start, end+1):
                pic = work / f"page-{index:0{len(str(pages))}d}.jpg"
                if not 0 < pic.stat().st_size <= MIB:
                    raise ValueError()
                pic.replace(output / f"{index}.jpg")
            progress(end, pages)
    elif kind == "pptx":
        if not pptx or not os.access(pptx, os.X_OK):
            raise FileNotFoundError()
        # Use the same native slide reader and renderer as the booth. No VBA or Office.
        run([pptx, path, work, "--system-fonts", "--render", "--rehearsal"], work, 180)
        report = json.loads((work / "report.json").read_bytes())
        pages = report["slides"]
        if not 1 <= pages <= MAX_PAGES:
            raise ValueError()
        if any(f["status"] == "missing" for f in report["fonts"]):
            warnings.append("Check font substitutions at the booth.")
        slides = report["per_slide"]
        if len(slides) != pages:
            raise ValueError()
        def where(field):
            affected = [str(n) for n, page in enumerate(slides, 1) if page.get(field) and not page.get("hidden")]
            if not affected:
                return ""
            label = "slide " if len(affected) == 1 else "slides "
            return label + ", ".join(affected[:5]) + (f" and {len(affected)-5} more" if len(affected) > 5 else "")
        if positions := where("skipped"):
            warnings.append(f"Review the missing objects on {positions} in PowerPoint.")
        if positions := where("simplified"):
            warnings.append(f"Check the diagram layout on {positions} in the slide preview.")
        if all("missing_media" in page for page in slides):
            extra["streamsChecked"] = True
            clips = sum(page["clips"] for page in slides)
            if positions := where("missing_media"):
                extra["mediaPages"] = [n for n, page in enumerate(slides, 1)
                                       if page.get("missing_media") and not page.get("hidden")]
                kind_name = ("Video" if where("video_failed") == positions and not where("audio_failed") else
                             "Audio" if where("audio_failed") == positions and not where("video_failed") else "Media")
                extra["mediaIssue"] = f"{kind_name} unavailable on {positions}. Insert it again in PowerPoint. Replace this file."
        extra["builds"] = []
        extra["hidden"] = []
        for n, info in enumerate(report["per_slide"], 1):
            playback[n] = info.get("playback_key") or digest
            if info.get("hidden"):
                extra["hidden"].append(n)
            count = info.get("builds", 0)
            extra["builds"].append([False] * (count+1))
            for step in range(1, count+1):
                (work / "own" / f"{n:03}-{step}.jpg").replace(output / f"{n}-{step}.jpg")
            (work / "own" / f"{n:03}.jpg").replace(output / f"{n}.jpg")
            os.link(output / f"{n}.jpg", output / f"{n}-{count+1}.jpg")
            progress(n, pages)
        steps = sum(map(len, extra["builds"]))
    elif kind == "mp4":
        decode(path, work)
        with suppress(ValueError, OSError, subprocess.SubprocessError):
            seconds = run(["ffprobe", "-v", "error", "-protocol_whitelist", "file", "-f", "mov",
                           "-show_entries", "format=duration", "-of", "csv=p=0", path], work, 10)
            extra["seconds"] = round(float(seconds))
        clips = 1
    else:
        decode(path, work, output / "1.jpg")
        pages = 1
    keys, proofs = [], []
    for page in range(1, pages + 1):
        # Hash rendered content, independent of the file, position and slide ID.
        with (output / f"{page}.jpg").open("rb") as pic:
            keys.append(hashlib.file_digest(pic, "sha256").hexdigest())
        builds = extra.get("builds")
        frames = []
        if builds:
            for index in range(1, len(builds[page-1])+1):
                with (output / f"{page}-{index}.jpg").open("rb") as pic:
                    frames.append(hashlib.file_digest(pic, "sha256").hexdigest())
        proofs.append(signature([kind, keys[-1], frames, playback.get(page), page in extra.get("hidden", [])]))
    return {"proofs": proofs, "pages": pages, "clips": clips, "steps": steps or pages, "warnings": warnings, "keys": keys, **extra}


class Rehearsal:
    def __init__(self, plan):
        self.plan, self.db = plan, plan.db
        self.root = (plan.assets.root / "rehearsal").resolve()
        self.root.mkdir(mode=0o700, exist_ok=True)
        self.pptx = os.environ.get("MP_PLAN_PPTX_WORKER") or shutil.which("pptx_check")
        self.db.execute("""CREATE TABLE IF NOT EXISTS plan_rehearsal (
            version TEXT PRIMARY KEY, booth TEXT NOT NULL, digest TEXT NOT NULL, report TEXT NOT NULL)""")
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS plan_image_decks (
                booth TEXT, deck TEXT, versions TEXT NOT NULL, PRIMARY KEY(booth,deck));
            CREATE TABLE IF NOT EXISTS plan_page_proofs (
                booth TEXT, asset TEXT, proofs TEXT NOT NULL, PRIMARY KEY(booth,asset));
            CREATE TABLE IF NOT EXISTS plan_join_proofs (
                booth TEXT, document TEXT, clip TEXT, proof TEXT NOT NULL, checked INTEGER,
                PRIMARY KEY(booth,document,clip));
            CREATE TRIGGER IF NOT EXISTS remove_page_proofs AFTER DELETE ON plan_assets BEGIN
                DELETE FROM plan_page_proofs WHERE booth=OLD.booth AND asset=OLD.id;
            END;
        """)
        self.waiting = {}
        self.running = ""
        self.progress = {}
        self.wake = asyncio.Event()
        self.renderer = asyncio.Lock()
        self.db.commit()

    def queue(self, booth, version, digest, kind, retry=False):
        if not re.fullmatch(r"(?:canva-p)?[0-9a-f]{32}", version):
            return
        if version in self.waiting or version == self.running:
            return
        existing = self.db.execute("SELECT digest,report FROM plan_rehearsal WHERE version=?", (version,)).fetchone()
        if existing and existing["digest"] == digest and not retry:
            report = json.loads(existing["report"])
            stale = report.get("engine") != check_engine(kind, self.pptx) or (kind == "pptx" and self.pptx and report.get("pages") and not report.get("streamsChecked"))
            if not stale and report["state"] != "booth" and (not report.get("pages") or ("keys" in report and (self.root / version).is_dir())):
                return
        self.waiting[version] = (booth, digest, kind, False, not retry and not existing)
        self.wake.set()

    async def reuse(self, booth, digest, kind, output):
        # Look up the proof after earlier jobs finish. A burst of identical
        # uploads needs only one conversion. Link previews off the event loop,
        # in the same temporary directory as a new conversion.
        engine = check_engine(kind, self.pptx)
        for prior in self.db.execute("SELECT version,report FROM plan_rehearsal WHERE booth=? AND digest=?",
                                     (booth, digest)).fetchall():
            old = json.loads(prior["report"])
            if (old.get("state") != "ok" or "proofs" not in old or old.get("mediaIssue")
                    or old.get("engine") != engine):
                continue
            try:
                await asyncio.to_thread(shutil.copytree, self.root / prior["version"], output, copy_function=os.link)
            except OSError:
                await asyncio.to_thread(shutil.rmtree, output, ignore_errors=True)
                return None
            old.pop("changes", None)
            old["reused"] = True
            return old

    def media(self, row, retry=False, *, previous=None):
        kind = row["name"].rsplit(".", 1)[-1].lower()
        if (previous and not retry and previous["booth"] == row["booth"]
                and previous["digest"] == row["digest"]):
            old = self.report(previous["blob"], internal=True)
            if (old.get("state") == "ok" and "proofs" in old and not old.get("mediaIssue")
                    and old.get("engine") == check_engine(kind, self.pptx)):
                # PUT retires the old version immediately, before the queue
                # can see it. A directory rename preserves every checked build.
                try:
                    (self.root / previous["blob"]).replace(self.root / row["blob"])
                except OSError:
                    pass
                else:
                    old.pop("changes", None)
                    old["reused"] = True
                    with self.db:
                        self.record(row["booth"], row["blob"], row["digest"], kind, old)
                    self.plan.speakers.settle(row["blob"])
                    return
        self.queue(row["booth"], row["blob"], row["digest"], kind, retry)

    def report(self, version, *, internal=False):
        if version == self.running or version in self.waiting:
            return {"state": "checking", **self.progress.get(version, {})}
        row = self.db.execute("SELECT report FROM plan_rehearsal WHERE version=?", (version,)).fetchone()
        result = json.loads(row["report"]) if row else {"state":"booth"}
        if not internal:
            result.pop("keys", None)
            result.pop("proofs", None)
            result.pop("engine", None)
        return result

    def compare(self, before, after):
        def collect(versions):
            pages = []
            for v in versions:
                report = self.report(v, internal=True)
                if report.get("mediaIssue") or not report.get("proofs"):
                    return []
                pages.extend(report["proofs"])
            return pages
        old, new = collect(before), collect(after)
        if not old or not new:
            return
        current = self.report(after[0], internal=True)
        current["changes"] = changes(old, new)
        self.db.execute("UPDATE plan_rehearsal SET report=? WHERE version=?", (json.dumps(current),after[0]))

    def exists(self, version, digest):
        table, key = ("plan_canva", "id") if version.startswith("canva-p") else ("plan_assets", "blob")
        return self.db.execute(f"SELECT 1 FROM {table} WHERE {key}=? AND digest=?", (version, digest)).fetchone()

    def picture(self, version, page):
        info = self.report(version)
        if info.get("state") == "ok" and 1 <= page <= info["pages"]:
            path = self.root / version / f"{page}.jpg"
            if path.is_file():
                return path

    def record(self, booth, version, digest, kind, result):
        """Write the report and stable page proofs in the caller's asset transaction."""
        result["at"] = int(time.time())
        result["engine"] = check_engine(kind, self.pptx)
        if result.get("proofs") and not result.get("mediaIssue"):
            asset = self.db.execute("SELECT id FROM plan_assets WHERE booth=? AND blob=?", (booth, version)).fetchone()
            if asset:
                last = self.db.execute("SELECT proofs FROM plan_page_proofs WHERE booth=? AND asset=?",
                                       (booth, asset[0])).fetchone()
                if last:
                    result["changes"] = changes(json.loads(last[0]), result["proofs"])
                self.db.execute("INSERT OR REPLACE INTO plan_page_proofs VALUES (?,?,?)",
                                (booth, asset[0], json.dumps(result["proofs"])))
        self.db.execute("INSERT OR REPLACE INTO plan_rehearsal VALUES (?,?,?,?)",
                        (version, booth, digest, json.dumps(result)))

    async def render(self, booth, path, kind, digest, work, output, progress, *, allow_reuse=True):
        async with self.renderer:
            if allow_reuse:
                cached = await self.reuse(booth, digest, kind, output)
                if cached is not None:
                    return cached
            output.mkdir()
            return await asyncio.to_thread(inspect, path.resolve(), kind, digest,
                                           work, output, self.pptx, progress)

    async def preflight(self, booth, stage, version, kind, digest, checking, replacing):
        """Check a resumable upload before switching the saved version."""
        from aiohttp import web
        loop = asyncio.get_running_loop()

        def progress(done, total):
            loop.call_soon_threadsafe(checking.update, {"done": done, "total": total})

        with tempfile.TemporaryDirectory(dir=self.root) as tmp:
            work = Path(tmp)
            output = work / "previews"
            try:
                result = await self.render(booth, stage, kind, digest, work, output, progress)
            except FileNotFoundError:
                if replacing:
                    raise web.HTTPServiceUnavailable(
                        text="The renderer is unavailable. The previous file is still in use.") from None
                return {"state": "booth", "message": MISSING}
            except (OSError, subprocess.TimeoutExpired):
                raise web.HTTPServiceUnavailable(text="Check interrupted. Try again.") from None
            except (ValueError, KeyError, TypeError, subprocess.SubprocessError, IndexError):
                raise web.HTTPUnprocessableEntity(text=FAIL) from None
            output.replace(self.root / version)
            return result | {"state": "ok"}

    async def worker(self):
        while True:
            await self.wake.wait()
            if not self.waiting:
                self.wake.clear()
                continue
            version = self.running = next(iter(self.waiting))
            booth, digest, kind, retrying, allow_reuse = self.waiting.pop(version)
            if not self.exists(version, digest):
                self.running = ""
                continue
            source = self.plan.canva.root if kind == "canva" else self.plan.assets.root
            loop = asyncio.get_running_loop()
            def progress(done, total):
                loop.call_soon_threadsafe(self.progress.__setitem__, version,
                                          {"done":done, "total":total, "retrying":retrying})
            try:
                with tempfile.TemporaryDirectory(dir=self.root) as tmp:
                    work = Path(tmp)
                    output = work / "previews"
                    result = await self.render(booth, source / version, kind, digest, work, output,
                                               progress, allow_reuse=allow_reuse)
                    if self.exists(version, digest):
                        shutil.rmtree(self.root / version, ignore_errors=True)
                        output.replace(self.root / version)
                    result.update(state="ok")
            except FileNotFoundError:
                result = {"state":"booth", "message":MISSING}
            except (ValueError, KeyError, TypeError, OSError, subprocess.SubprocessError, IndexError) as exc:
                # Retry this version once, behind any other files. A replacement or
                # removal purges the queued job. Never publish the first failure.
                if not retrying and self.exists(version, digest):
                    self.running = ""
                    self.progress[version] = {"retrying": True}
                    self.waiting[version] = (booth, digest, kind, True, False)
                    self.plan.gateway.plans_changed(booth)
                    continue
                interrupted = isinstance(exc, (OSError, subprocess.TimeoutExpired)) or (
                    isinstance(exc, subprocess.CalledProcessError) and exc.returncode < 0)
                result = {"state":"error", "message":"Check interrupted. Try again." if interrupted else FAIL,
                          "interrupted":interrupted}
            self.running = ""
            self.progress.pop(version, None)
            if self.exists(version, digest):
                with self.db:
                    self.record(booth, version, digest, kind, result)
                self.plan.speakers.settle(version)
                self.plan.gateway.plans_changed(booth)

    async def context(self, _):
        for row in self.db.execute("SELECT * FROM plan_assets"):
            self.media(row)
        for row in self.db.execute("SELECT * FROM plan_canva"):
            self.queue(row["booth"], row["id"], row["digest"], "canva")
        for version, digest in self.db.execute("SELECT version,digest FROM plan_rehearsal").fetchall():
            if not self.exists(version, digest):
                self.purge(version)
        for (code,) in self.db.execute("SELECT code FROM plan_anchor_updates").fetchall():
            self.plan.speakers.finish_replacement(code)
        for (code,) in self.db.execute("SELECT DISTINCT code FROM plan_upload_parts").fetchall():
            self.plan.speakers.resume(code)
        worker = asyncio.create_task(self.worker())
        try:
            yield
        finally:
            worker.cancel()
            with suppress(asyncio.CancelledError):
                await worker

    def purge(self, version):
        if re.fullmatch(r"(?:canva-p)?[0-9a-f]{32}", version):
            self.waiting.pop(version, None)
            self.progress.pop(version, None)
            with self.db:
                self.db.execute("DELETE FROM plan_rehearsal WHERE version=?", (version,))
                self.db.execute("DELETE FROM plan_image_decks WHERE ? IN (SELECT value FROM json_each(versions))", (version,))
            shutil.rmtree(self.root / version, ignore_errors=True)

    def image_order(self, booth, deck, images):
        """The order submitted to the booth may differ from shelf/upload order."""
        from slide_order import deck_id
        saved = self.db.execute("SELECT versions FROM plan_image_decks WHERE booth=? AND deck=?",
                                (booth, deck)).fetchone()
        if saved:
            by_version = {f["version"]: f for f in images}
            chosen = [by_version[v] for v in json.loads(saved[0]) if v in by_version]
            return chosen if deck_id(chosen) == deck else []
        # Older decks were normally assembled in numeric filename order. The
        # booth hash must prove every file version and position, even on ties.
        if deck_id(images) == deck:
            return images
        ordered = sorted(images, key=lambda f: [int(p) if i % 2 else p.casefold()
                                               for i, p in enumerate(re.split(r"([0-9]+)", f["name"]))])
        return ordered if deck_id(ordered) == deck else []

    def joins(self, booth, doc, files, speakers):
        """Resolve only real, contiguous deck → clip → deck edges from the saved order."""
        from plan_materials import occurrence
        from aiohttp import web
        document = doc["id"]
        files = [f for f in files if f["document"] == document]
        clips = {f'myplan-{f["id"]}-{f["version"]}': f for f in files if f.get("mime") == "video/mp4"}
        if not clips:
            return []
        reports = {}
        def checked(version):
            if version not in reports:
                reports[version] = self.report(version, internal=True)
            return reports[version]

        def page(entry):
            if not entry or not entry.get("n") or not entry.get("version"):
                return None
            report = checked(entry["version"])
            n = entry["n"]
            if report.get("mediaIssue") or len(report.get("proofs", [])) < n:
                return None
            return [report.get("engine"), report["proofs"][n-1], entry.get("step",1)]

        results = []
        for group in doc.get("segments", []):
            items = group.get("items", [])
            seen = set()
            for idx, root in enumerate(items):
                pid = root.get("presentation", {}).get("presentationId")
                if not pid or root["id"] in seen:
                    continue
                try:
                    _, cards, _, _ = occurrence(group, idx)
                except web.HTTPException:
                    continue
                seen.update(c["id"] for c in cards)
                if not any(c["id"] in clips for c in cards):
                    continue
                guest = next((s for s in speakers if s["document"] == document and s["item"] == root["id"]
                              and s.get("target")), None)
                if guest and (not guest.get("assigned") or guest["target"] != pid):
                    continue
                order = guest.get("order", []) if guest else []
                if not guest:
                    # Files attached by the PIC also work without a guest invitation.
                    sources = [f for f in files if f.get("presentationId") == pid
                               or pid == 'plan-deck-'+f["id"]+'-'+f["version"]]
                    if pid.startswith("images-"):
                        images = [dict(f, blob=f["version"]) for f in files
                                  if f["item"] == root["id"] and f.get("mime","").startswith("image/")]
                        sources = self.image_order(booth, pid, images)
                    canva = {"id":pid, "check":checked(pid)} if pid.startswith("canva-p") else None
                    if not canva and not sources:
                        continue
                    value = {"canva":canva, "files":[dict(f,check=checked(f["version"])) for f in sources]}
                    self.plan.speakers.running_order(value, cards, pid)
                    order = value.get("order", [])
                if pid.startswith("images-"):
                    # Each image is page 1 of its own asset. Its position in
                    # the presentation is a separate, user-visible number.
                    source_files = guest["files"] if guest else sources
                    numbers = {f["version"]: i for i, f in enumerate(
                        (f for f in source_files if f.get("after") is None), 1)}
                    order = [entry | {"slide": numbers[entry["version"]]}
                             if entry.get("version") in numbers and not entry.get("video") else entry
                             for entry in order]
                by_id = {c["id"]:c for c in cards}
                for at, entry in enumerate(order):
                    asset = clips.get(entry.get("card"))
                    if not asset or not entry.get("video") or at == 0 or at+1 == len(order):
                        continue
                    left, right = order[at-1], order[at+1]
                    before, after = page(left), page(right)
                    check = checked(asset["version"])
                    if not before or not after or check["state"] != "ok":
                        continue
                    clip = by_id[entry["card"]]
                    playback = clip["media"].get("playback", {})
                    start, end = playback.get("startMs",0), playback.get("endMs")
                    if (type(start) is not int or start < 0 or end is not None and (type(end) is not int or end <= start)):
                        continue
                    context = [group.get("id"), group.get("media"), root["id"], guest is not None]
                    for part in (left, entry, right):
                        card = by_id[part["card"]]
                        source = card.get("presentation",card.get("media", {}))
                        context.append([part["card"],source.get("displayPresetId"),source.get("displayOverride")])
                    media = self.db.execute("SELECT digest FROM plan_assets WHERE booth=? AND blob=?",
                                            (booth,asset["version"])).fetchone()
                    if not media:
                        continue
                    proof = signature([context, before, media[0], playback, check.get("engine"), after])
                    last = self.db.execute("SELECT proof,checked FROM plan_join_proofs WHERE booth=? AND document=? AND clip=?",
                                           (booth,document,clip["id"])).fetchone()
                    # Reuse playback evidence independently of absolute slide number, but
                    # never accept a belated acknowledgement of a superseded version.
                    visit = signature([proof, str(doc.get("revision")), left["version"], right["version"], asset["version"]])
                    results.append({"clip":clip["id"], "name":asset["name"], "item":asset["item"], "asset":asset["id"],
                                    "version":asset["version"], "before":left, "after":right, "start":start, "end":end,
                                    "auto":playback.get("onEnd") in ("MEDIA_END_NEXT",2),
                                    "loop":playback.get("onEnd") in ("MEDIA_END_LOOP",1),
                                    "inherit":playback.get("onEnd") in ("MEDIA_END_INHERIT",3),
                                    "token":visit, "_proof":proof,
                                    "watched":last[1] if last and last[0] == proof else None})
        return results

    def _pending_rundowns(self, booth):
        # A transition belongs to the confirmed sequence. Only the author can
        # see a pending edit, but every PIC must wait for the same sequence.
        return {r[0] for r in self.db.execute(
            "SELECT document FROM plan_pending WHERE booth=? AND kind='editRundown'", (booth,))}

    async def acknowledge(self, request):
        from aiohttp import web
        from access import object_body
        from plan_assets import NO_STORE
        account = self.plan.account(self.plan.identity(request))
        booth, doc = request.match_info["id"], request.match_info["doc"]
        self.plan.paired(booth, account)
        data = await object_body(request)
        saved = self.db.execute("SELECT payload FROM plan_snapshots WHERE booth=?", (booth,)).fetchone()
        current = saved and next((d for d in json.loads(saved[0]).get("rundowns", [])
                                  if d["id"] == doc and not d.get("archived")), None)
        if current and doc not in self._pending_rundowns(booth):
            for part in self.joins(booth, current, self.plan.assets.shelf(booth), self.plan.speakers.for_pic(booth)):
                if part["token"] == data.get("token"):
                    with self.db:
                        self.db.execute("INSERT OR REPLACE INTO plan_join_proofs VALUES (?,?,?,?,?)",
                                        (booth,doc,part["clip"],part["_proof"],int(time.time())))
                    self.plan.gateway.plans_changed(booth)
                    return web.json_response({"accepted":True},headers=NO_STORE)
        raise web.HTTPConflict(text="The sequence changed. Open the current transition and play it again.")

    def rundowns(self, booth, snapshot, pending, files, speakers):
        # Rebuild the cheap timeline from the current revision, including the
        # PIC's pending changes. Media results are immutable per asset version.
        docs = {doc["id"]:doc for doc in snapshot.get("rundowns", [])}
        waiting_for_booth = self._pending_rundowns(booth)
        for edit in pending:
            if edit["kind"] == "editRundown":
                waiting_for_booth.add(edit["id"])
                if edit.get("draft"):
                    docs[edit["id"]] = edit["draft"]
        packages = {r[0] for r in self.db.execute("SELECT id FROM plan_canva WHERE booth=?", (booth,))}
        library = {p["id"] for p in snapshot.get("presentations", [])}
        filenames = {f["version"]: f.get("name") for f in files}
        by_card = {}
        references = {f["version"] for guest in speakers for f in guest["files"]
                      if f.get("reference") and not f.get("placed")}
        for f in files:
            if f["version"] in references:
                continue
            by_card.setdefault((f["document"], f["item"]), []).append(f["version"])
        for guest in speakers:
            if package := guest.get("canva"):
                filenames[package["id"]] = package.get("name")
                by_card.setdefault((guest["document"],guest["item"]), []).append(package["id"])
        result = {}
        for key, doc in docs.items():
            if doc.get("archived"):
                continue
            cues = [item for group in doc.get("segments", []) for item in group.get("items", [])]
            seen, ids = set(), {card["id"] for card in cues}
            clock = done = pages = steps = clips = waiting = local = booth_only = total = 0
            retrying = 0
            issues, revised = [], []
            for card in cues:
                item = card["id"]
                pid = (card.get("presentation") or {}).get("presentationId")
                versions = list(by_card.get((key,item), ()))
                if pid in packages and pid not in versions:
                    versions.append(pid)
                def issue(message, kind="reference", version=None):
                    entry = {"item":item, "offset":clock, "message":message, "kind":kind}
                    if version:
                        entry["version"] = version
                    if name := filenames.get(version):
                        entry["file"] = name
                    issues.append(entry)
                if pid and pid not in packages and pid not in library:
                    issue("Presentation missing from the latest booth library.")
                if ((card.get("placement") or {}).get("anchorItemId") or item) not in ids:
                    issue("The card used for placement is missing.")
                if (pid and pid not in packages or card.get("media")) or not versions and "placeholder" in card:
                    local += 1
                for version in versions:
                    if version in seen:
                        continue
                    seen.add(version)
                    total += 1
                    report = self.report(version)
                    if delta := report.get("changes"):
                        if any(delta[k] for k in ("added","removed","changed","reordered")):
                            revised.append({"file":filenames.get(version) or "Slides", "version":version, **delta})
                    if report["state"] == "checking":
                        waiting += 1
                        if report.get("retrying"):
                            retrying += 1
                    elif report["state"] == "error":
                        issue(report["message"], "interrupted" if report.get("interrupted") else "file", version)
                    elif report["state"] == "booth":
                        booth_only += 1
                        local += 1
                    else:
                        if report.get("mediaIssue"):
                            # Keep previews and slide anchors available during repair.
                            issue(report["mediaIssue"], "embedded", version)
                        else:
                            done += 1
                        pages += report["pages"]
                        steps += report["steps"]
                        clips += report["clips"]
                        for warning in report["warnings"]:
                            issue(warning, "note", version)
                clock += int(card.get("durationSeconds") or 0)
            joins = [] if key in waiting_for_booth else self.joins(booth, doc, files, speakers)
            for join in joins:
                join.pop("_proof", None)
            result[key] = dict(joins=joins, revisions=revised, revision=str(doc.get("revision", "0")), cards=len(cues),
                               transitions=max(0,len(cues)-1), seconds=clock, checked=done, total=total,
                               pages=pages, clips=clips, steps=steps, waiting=waiting, retrying=retrying,
                               local=local, boothOnly=booth_only, issues=issues)
        return result

    async def retry(self, request):
        from aiohttp import web
        from plan_assets import NO_STORE
        account = self.plan.account(self.plan.identity(request))
        booth, doc = request.match_info["id"], request.match_info["doc"]
        self.plan.paired(booth, account)
        self.plan.gateway.spend("rehearse:"+account, 10, 600)
        failed_only = request.query.get("failed") == "1"
        for row in self.db.execute("SELECT * FROM plan_assets WHERE booth=? AND document=?", (booth,doc)):
            report = self.report(row["blob"])
            if not failed_only or report["state"] == "error" or report.get("mediaIssue"):
                self.media(row, True)
        for row in self.db.execute("""SELECT c.* FROM plan_canva c WHERE c.booth=? AND
            (EXISTS(SELECT 1 FROM plan_speakers s WHERE s.canva=c.id AND s.document=?) OR
             EXISTS(SELECT 1 FROM plan_snapshots s, json_each(s.payload,'$.rundowns') AS r
                WHERE s.booth=c.booth AND json_extract(r.value,'$.id')=? AND instr(r.value,c.id)>0))""",
                                   (booth,doc,doc)):
            if not failed_only or self.report(row["id"])["state"] == "error":
                self.queue(booth,row["id"],row["digest"],"canva",True)
        self.plan.gateway.plans_changed(booth)
        return web.json_response({"accepted":True},headers=NO_STORE)
