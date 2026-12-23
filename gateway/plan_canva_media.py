"""Turn one verified Canva page into a media attachment, independently of the deck library."""
import asyncio
import base64
from dataclasses import dataclass
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

from aiohttp import web
from plan_assets import MIB, checked_name, matches_file

INVALID = "Check the public Canva link again. The saved page is unavailable."
EXPORT = "Cannot verify this animation. Choose Poster or attach an MP4 exported from Canva."
ENV = {k: os.environ[k] for k in ("PATH", "LD_LIBRARY_PATH", "LANG") if k in os.environ}


def probe(path):
    response = subprocess.run(["ffprobe", "-v", "error", "-protocol_whitelist", "file", "-f", "mov",
        "-show_entries", "format=duration:stream=codec_type", "-of", "json", str(path)],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        env=ENV, timeout=12, check=True)
    meta = json.loads(response.stdout)
    kinds = {s["codec_type"] for s in meta["streams"]}
    ms = round(float(meta["format"]["duration"]) * 1000)
    if "video" not in kinds or not 0 < ms <= 600000:
        raise ValueError(EXPORT)
    return ms, "audio" in kinds


def manifest(stream):
    header = stream.readline(MIB)
    if not header.endswith(b"\n"):
        raise ValueError(INVALID)
    source = json.loads(header)
    pages = []
    offset = stream.tell()
    for index, (label, size, thumb, mov) in enumerate(source["slides"], 1):
        page = int(label.split(".")[0])
        if page == len(pages) + 1:
            pages.append([])
        if page != len(pages) or not 1 <= page <= 150 or len(pages[-1]) >= 33:
            raise ValueError(INVALID)
        if not (0 < size <= 32 * MIB and 0 < thumb <= 2 * MIB and 0 <= mov <= 1536 * MIB):
            raise ValueError(INVALID)
        pages[-1].append((index, offset, size, thumb, mov))
        offset += size + thumb + mov
    if not pages or offset != os.fstat(stream.fileno()).st_size:
        raise ValueError(INVALID)
    return source, pages


def preview(job, ident, name):
    result = []
    with (job / "ready").open("rb") as stream:
        source, pages = manifest(stream)
        remaining = 2500 * 1024
        for number, parts in enumerate(pages, 1):
            _, offset, size, thumb, _ = parts[-1]
            stream.seek(offset + size)
            image = stream.read(thumb) if thumb <= min(remaining, 96 * 1024) else b""
            remaining -= len(image)
            info = {"thumbnail": base64.b64encode(image).decode(), "motion": False, "audio": False, "millis": 0}
            if number not in source.get("review", []) and any(p[-1] for p in parts):
                try:
                    details = [probe(job / f"{index:03}.mov") if mov else (1000, False)
                               for index, _, _, _, mov in parts]
                    info.update(motion=True, audio=any(d[1] for d in details), millis=sum(d[0] for d in details))
                except (OSError, ValueError, KeyError, subprocess.SubprocessError):
                    pass  # A still is safe even when motion cannot be confirmed.
            result.append(info)
    return {"id": ident, "name": name, "pages": result}


def encode(steps, output):
    """Preserve clip order and pad only silent sections of a page that has audio."""
    audio = any(s[2] for s in steps)
    command = ["ffmpeg", "-nostdin", "-loglevel", "error", "-filter_complex_threads", "2"]
    filters, streams = [], []
    for i, (path, millis, sound) in enumerate(steps):
        seconds = millis / 1000
        command += ["-threads", "1", "-protocol_whitelist", "file"]
        if path.suffix == ".jpg":
            command += ["-f", "image2", "-loop", "1", "-t", "1"]
        else:
            command += ["-f", "mov"]
        command += ["-i", str(path)]
        filters.append(f"[{i}:v]setpts=PTS-STARTPTS,format=yuv420p,setsar=1[v{i}]")
        streams.append(f"[v{i}]")
        if audio:
            start = f"[{i}:a]aresample=48000,apad" if sound else "anullsrc=r=48000:cl=stereo"
            filters.append(f"{start},atrim=duration={seconds},asetpts=PTS-STARTPTS[a{i}]")
            streams.append(f"[a{i}]")
    filters.append("".join(streams) + f"concat=n={len(steps)}:v=1:a={int(audio)}[out]" + ("[sound]" if audio else ""))
    command += ["-filter_complex", ";".join(filters), "-map", "[out]"]
    if audio:
        command += ["-map", "[sound]", "-c:a", "aac", "-b:a", "192k"]
    command += ["-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-threads", "3",
                "-fps_mode", "vfr", "-movflags", "+faststart", "-f", "mp4", str(output)]
    subprocess.run(command, env=ENV, timeout=145, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL, check=True)
    duration, sound = probe(output)
    if sound != audio or abs(duration - sum(s[1] for s in steps)) > 250:
        raise ValueError(EXPORT)


@dataclass(frozen=True)
class Selection:
    path: Path
    page: int
    name: str
    ext: str
    checksum: str

    def origin(self, stage):
        # Only the paired booth sees the public source, never the file list or a log.
        with self.path.open('rb') as stream:
            source, _ = manifest(stream)
        version = source.get('version')
        if not version:
            return ''
        return json.dumps({'url': source['url'], 'version': version, 'page': self.page,
                           'video': self.ext == '.mp4', 'audio': self.ext == '.mp4' and probe(stage)[1]},
                          separators=(',', ':'))

    def write(self, stage, maximum):
        with self.path.open("rb") as stream:
            if hashlib.file_digest(stream, "sha256").hexdigest() != self.checksum:
                raise ValueError(INVALID)
            stream.seek(0)
            source, pages = manifest(stream)
            parts = pages[self.page - 1]
            if self.ext == ".jpg":
                _, offset, size, _, _ = parts[-1]
                stream.seek(offset)
                with stage.open("xb") as out:
                    out.write(stream.read(size))
            else:
                if not any(p[-1] for p in parts) or self.page in source.get("review", []):
                    raise ValueError(EXPORT)
                with tempfile.TemporaryDirectory(dir=stage.parent) as work:
                    steps = []
                    for index, offset, size, thumb, mov in parts:
                        stream.seek(offset + (size + thumb if mov else 0))
                        target = Path(work) / (str(index) + (".mov" if mov else ".jpg"))
                        with target.open("xb") as out:
                            left = mov or size
                            while left:
                                chunk = stream.read(min(left, MIB))
                                if not chunk:
                                    raise ValueError(INVALID)
                                out.write(chunk)
                                left -= len(chunk)
                        steps.append((target, *(probe(target) if mov else (1000, False))))
                    encode(steps, stage)
        size = stage.stat().st_size
        if size > maximum:
            raise web.HTTPUnprocessableEntity(text="The Canva file is too large. Export a smaller copy.")
        with stage.open("rb") as out:
            if not matches_file(out.read(16), self.ext):
                raise ValueError(INVALID)
            out.seek(0)
            return size, hashlib.file_digest(out, "sha256").hexdigest()

    async def download(self, stage, maximum):
        try:
            return await asyncio.to_thread(self.write, stage, maximum)
        except (IndexError, KeyError, TypeError, ValueError, OSError, subprocess.SubprocessError) as err:
            raise web.HTTPUnprocessableEntity(text=EXPORT if self.ext == ".mp4" else INVALID) from err


def select(packages, booth, body):
    ident, page, video = body.get("package"), body.get("page"), body.get("video")
    if (not isinstance(ident, str) or not re.fullmatch("canva-p[a-f0-9]{32}", ident) or
            type(page) is not int or not 1 <= page <= 150 or type(video) is not bool):
        raise web.HTTPBadRequest(text=INVALID)
    row = packages.db.execute("SELECT * FROM plan_canva WHERE booth=? AND id=?", (booth, ident)).fetchone()
    if not row:
        raise web.HTTPNotFound(text=INVALID)
    title = re.sub(r'[/\\:*?<>|"\x00-\x1f]', "-", row["name"]).strip().encode()[:150].decode(errors="ignore")
    name, ext = checked_name(f"{title or 'Canva'} · {page}" + (".mp4" if video else ".jpg"))
    return Selection(packages.root / ident, page, name, ext, row["digest"])
