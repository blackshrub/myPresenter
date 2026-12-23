#!/usr/bin/env python3
"""Prepare motion backgrounds on the server, outside the live playback path.

Build core's render_song binary first. Preview the booth store or a JSON export with
  python3 tools/song-scenes.py library.db 'Song title' imports/media/backgrounds
Add --generate to spend up to two image and two video jobs for this song.
Requires BYTEPLUS_ARK_API_KEY and ffmpeg. Reuse the same output directory to
resume. The booth loads these files at startup or on normal background import.
"""
import argparse
import base64
import fcntl
import json
import os
from pathlib import Path
import sqlite3
import statistics
import subprocess
import tempfile
import time
import urllib.request


# A lyric becomes a visual action. Keep the object, camera and color story
# across the song. Send only this art direction to ModelArk, never the words.
IMAGERY = {
    "clay-vessel": (
        "Being shaped and filled. A striking contemporary art installation at the right edge: "
        "a single unfinished open bowl sculpted entirely from curved shards of contemporary "
        "stained glass in cobalt, luminous cyan and a few violet facets joined by fine dark seams. "
        "A softly irregular hand-shaped rim, ice-blue refractions along "
        "the curves, violet shadows. Low close angle, the bowl rises from the bottom right, "
        "a sculptural detail cropped by the right edge. Deep ink-blue seamless space. "
        "No table, pottery, terracotta, handles, flowers or ornament",
        "light fills the hollow from within, sending wider ribbons of glacial blue through the "
        "existing glass and a luminous reflection along the bottom edge",
        "caustic light slides slowly under the glass rim, the sculpted bowl is motionless"),
    "celebration": (
        "Many voices rising as one. An enormous sound wave made tangible as closely spaced "
        "translucent vermilion acrylic fins in an immersive light installation. Oblique macro "
        "view across a single radial fan expanding beyond the right edge, sharp tangerine rims "
        "and deep red internal reflections, a sliver of electric ultramarine at the far left. "
        "Midnight aubergine air between the two sides. No fabric, metallic gold or concert stage",
        "a wider cascade of vivid coral and orange edge lights ignites along the existing wave, "
        "with a stronger cobalt counterlight, like a room responding to one voice",
        "a single smooth wave of coral light rolls along the outer fins, no flashing"),
    "restoration": (
        "Healing the broken. A monumental midnight-blue ceramic surface with hairline fractures "
        "joined by translucent mineral inlay. A single continuous thread of warm light follows "
        "the repair. Contemporary sculpture, cropped macro view, no gold ornament",
        "the warm line connects the distant edges of the fracture and glows through the material",
        "warm light passes slowly through the repair, no movement of the pieces"),
    "unity": (
        "Many becoming one. A contemporary tensile textile sculpture with hundreds of separate "
        "filaments in cyan and magenta converging into one woven indigo strand",
        "light travels down each strand and gathers into a single pearlescent band",
        "a soft reflection follows the threads, their weave remains fixed"),
    "surrender": (
        "Letting go. A single translucent sheet of ultramarine silk suspended in deep blue air. "
        "Its folds relax into the lower edge, delicate lilac rim, large-scale fashion photography",
        "a broader sweep of soft lavender light reveals the open folds",
        "a rolling fold travels from the hem across the silk, billowing out and settling back "
        "with the fabric's weight, as in a slow-motion fashion film"),
    "freedom": (
        "Release and spaciousness. Large-scale abstract paper sculpture, a tight pleat of "
        "saturated persimmon opens into wide arcs against dark navy. Sharp tactile cut edges",
        "a wash of tangerine light passes through the open arcs into the space beyond",
        "a single diffuse shadow travels across the fixed pleats"),
    "grace": (
        "Mercy flowing over us. Macro fluid photography of a single weightless plume of milky "
        "opal pigment unfolding in a deep petrol-blue tank. Fine mint filaments, feathered tips",
        "a broad veil of pale jade light fills the existing plume from within",
        "the actual opal ink curls and billows underwater, its filaments folding around each "
        "other like a slow breaking wave, always within the left third"),
    "faithfulness": (
        "Steadfast through time. Minimal astrophotography over one sharp dark basalt spire. "
        "Long concentric trails of ice-blue stars around one steady point, midnight indigo",
        "the trails grow luminous around the same immovable center, revealing subtle violet arcs",
        "soft light progresses along the trails while the star at their axis stays fixed"),
    "love": (
        "Held in enduring love. Two immense enveloping arcs of frosted translucent resin "
        "nested closely like an embrace. Velvety rose light on plum, no heart shapes",
        "a glow of peach light diffuses through both embracing layers",
        "the inner reflection softly expands and settles along the arcs"),
    "peace": (
        "Rest and stillness. Quiet minimalist fine art photograph of a very low fog bank "
        "over a mirror-still lake, a small island suspended between slate-blue sky and water",
        "a cool silver band of light widens behind the distant island",
        "a bank of low mist rolls slowly across the shore, no camera or water motion"),
    "gratitude": (
        "An offering of thanks. Graphic cyanotype botanical print on dark blue cotton paper, "
        "elegant silhouettes of ripe grain in chalk and electric saffron, finely layered exposure",
        "the saffron outlines spread through the clustered grains and catch the paper texture",
        "an extremely soft sweep of light glides over the still printed image"),
    "sea": (
        "Trust amid uncertainty. Aerial close-up of a vast midnight ocean. One curling electric "
        "blue swell brushes the lower right corner, fine white foam seen from directly above",
        "the curling edge opens into a longer iridescent blue line around the perimeter",
        "a real ocean wave curls and breaks in slow motion along the right edge, white foam "
        "surges down the frame, trailing eddies drift away as the next swell arrives"),
    "refuge": (
        "Shelter and belonging. Monumental overlapping matte graphite walls of a minimal modern "
        "pavilion, a narrow coral-lit refuge on the far right in petrol-blue air",
        "a pool of coral light extends from the opening along the bottom of the frame",
        "fine haze floats in the opening and the architecture stays fixed"),
    "dawn": (
        "A new beginning. Ultra-long lens across overlapping ridgelines in saturated indigo, "
        "a precise apricot slit of light low on the far right horizon, clear cool shadows",
        "peach light spreads outwards behind the ridge, revealing two more layers of mist",
        "thin bands of mist slip between the low ridges"),
    "living-water": (
        "Renewal. An underwater macro study of a pristine sheet of water flowing over a smooth "
        "volcanic ledge, jade refractions on black basalt in the bottom right",
        "refracted turquoise light fans out across the basalt at the edges",
        "a continuous stream of water pours down over the rocks into the pool below, "
        "tiny droplets drift away in slow motion and ripples spread through the reflections"),
    "glory": (
        "Awe and vastness. A monumental floating slab of fluted optical glass in a dark blue "
        "light installation. A piercing arctic white edge splits into spectral blue on the right",
        "a wider field of blue-white refractions opens through the fluted edge",
        "the outer spectral reflections slowly shift, the glass stays still"),
    "cross": (
        "Sacrifice and hope. Two thin perpendicular slits of light cut a precise unadorned "
        "cross into an immense charcoal concrete wall at the right third. Cool white and crimson",
        "a brighter white core and soft crimson spill illuminate the grain of the wall",
        "drifting haze reveals shafts of light from the opening, the cross stays perfectly still"),
    "heavens": (
        "Vastness. Orbital photography of a paper-thin cyan atmospheric limb curving across "
        "the bottom right of a deep ultramarine void, pin-sharp and minimal",
        "a longer curve of luminous blue atmosphere reveals the scale of the planet",
        "the outer atmosphere delicately shimmers, no orbital camera motion"),
    "wilderness": (
        "Finding a way. Graphic aerial view of sweeping dune folds, an unbroken thin trail "
        "curves around the right edge. Rust-orange ridges and deep maroon negative space",
        "warm grazing light traces the trail beyond the first ridge",
        "a breath of wind lifts fine sand at the outer crest"),
    "fire": (
        "Renewed courage. Macro volcanic glass fractured by a single electric vermilion "
        "fissure on the far right, restrained ember glow against deep purple-black",
        "the same vein fills with clear coral light and illuminates nearby facets",
        "an ember glow travels gently through the fissure, no sparks or flicker"),
    "garden": (
        "New life. Botanical macro photography, one unfurling translucent green leaf seen "
        "edge-on against near-black teal, thin chartreuse veins, shallow optical focus",
        "backlight reveals a wider network of fine green veins within the same leaf",
        "soft reflected light passes over the veins as the tip barely stirs"),
    "night": (
        "Waiting with hope. Long exposure of a still dark lake, a thin periwinkle horizon "
        "and one distant peach reflection on the right. Inky near-black open sky",
        "the same peach reflection becomes wider and warmer against the cool dusk",
        "gentle ripples move through the small reflection"),
    "mountain": (
        "Overcoming. Telephoto detail of a monumental volcanic peak through deep blue cloud, "
        "a sharp acid-orange edge on the summit at the far right",
        "the light catches a second contour of the same summit as the clouds thin",
        "thin clouds drift below the static peak"),
    "light": (
        "Hope breaking through. A narrow diagonal cut of soft pearl light through a dark "
        "architectural void on the right, indigo, ice blue and a faint rose dispersion",
        "the opening spills a wider soft spectrum along the outer edges",
        "airy mist drifts through the cut of light, no camera movement"),
}


def art_direction(part, cue):
    subject, lift, drift = IMAGERY[cue["theme"]]
    energy = cue["energy"]
    tempo = ("bold geometry and crisp separation" if energy >= 0.60 else
             "quiet tension, soft falloff and intimate scale")
    placement = {
        "unity": "two distant corners and the lower edge",
        "surrender": "the lower left and bottom edge",
        "grace": "the far left edge, entering from the top",
        "faithfulness": "the upper left corner",
        "love": "the opposite outer edges framing the empty center",
        "peace": "the bottom fifth, the island on the far left",
        "gratitude": "the far left edge and the lower right corner",
    }.get(cue["theme"], "the outer right quarter and bottom fifth")
    image = (
        "16:9 cinematic still for a contemporary youth worship LED wall. Art direction of "
        "an experimental music film, premium gallery-scale light art, tactile and photoreal. "
        f"{subject}. Use {tempo}. Asymmetric composition with striking detail confined to "
        f"{placement}. The central 70 percent must remain smooth, "
        "dark, low contrast, continuous negative space for later typography. "
        "Rich clean blacks, controlled highlight bloom, subtle optical diffusion. "
        "No words, lettering, logos, people, UI, vignette box, borders, symbols other than those "
        "specified, aged interiors, sepia, vintage filters, stock devotional art, gold glitter "
        "or decorative flourishes. "
    )
    if part == "chorus":
        image += ("Relight the supplied frame. Preserve its exact camera, shapes, placement, "
                  f"materials and palette. This is the emotional release: {lift}. "
                  "Raise edge luminosity, preserve the dark reading area.")
    else:
        image += "A restrained first breath. Low indirect light, just a trace of the edge color."
    if cue["theme"] in {"cross", "refuge", "glory", "freedom"}:
        camera = ("A tiny cinematic sideways camera track in 3D space and smooth return. "
                  "Near surfaces move with subtle parallax against the far wall, less than "
                  "two percent of frame width. No rotation or zoom.")
    elif cue["theme"] in {"mountain", "wilderness", "heavens", "dawn"}:
        camera = ("A wide panoramic view. Barely pan across the landscape then ease back to "
                  "the first frame, less than three degrees total. No tilt, zoom or roll.")
    else:
        camera = "Locked camera. No pan or zoom."
    motion = (
        f"Seamless cinematic loop. {camera} Locked exposure. In the scene only this moves: {drift}. "
        + ("One broad, unhurried swell. " if part == "chorus" else "Slow continuous drift. ")
        + "The moving detail at the edge must be clearly visible within two seconds. "
        + "Keep the dark center still, the framing and palette unchanged. No cuts, "
          "focus changes, flicker, strobe, new objects, words or overlays."
    )
    if cue["theme"] == "sea":
        # The swell must be free to leave the shot. The overlap in GRADE
        # closes this loop. An identical end frame can freeze the ocean.
        motion = (
            "Live-action drone footage of a powerful moving ocean. Begin in mid-action. "
            "A long rolling wave breaks continuously from top to bottom along the right third. "
            "White foam rushes forward then curls into turbulent receding eddies. A second "
            "swell follows it. The foam must travel visibly throughout the shot. "
            "Hover above the ocean looking straight down. Keep the same deep navy palette "
            "and the central area dark. No cuts, words, new objects or camera movement."
        )
    return image, motion


ARK = "https://ark.ap-southeast.bytepluses.com/api/v3/"
TASKS = "contents/generations/tasks"
# This mask never moves. Compute it once, then reuse it on all three channels.
MASK = "'255*clip((0.46-abs(X/W-0.5))*10,0,1)*clip((0.47-abs(Y/H-0.5))*5,0,1)'"
GRADE = (
    "[0:v]fps=24,trim=start_frame=8:end_frame=160,setpts=PTS-STARTPTS,split[main][head];"
    "[main]trim=start_frame=24,setpts=PTS-STARTPTS[x];[head]trim=end_frame=24,setpts=PTS-STARTPTS[y];"
    "[x][y]xfade=transition=fade:duration=1:offset=4.333333,format=gbrp,split=3[a][b][mask];"
    "[b]curves=all='0/0 0.16/0.16 0.34/0.28 0.65/0.36 1/0.40'[dark];"
    f"[mask]trim=end_frame=1,geq=r={MASK}:g={MASK}:b={MASK}[shade];"
    "[a][dark][shade]maskedmerge,format=yuv420p"
)


def ark(path, data=None):
    key = os.getenv("BYTEPLUS_ARK_API_KEY")
    if not key:
        raise SystemExit("Set BYTEPLUS_ARK_API_KEY on the preparation server.")
    request = urllib.request.Request(ARK + path, headers={
        "Authorization": "Bearer " + key, "Content-Type": "application/json",
    }, data=json.dumps(data).encode() if data else None)
    with urllib.request.urlopen(request, timeout=150) as response:
        return json.load(response)


def save(path, data):
    tmp = path.with_suffix(".partial")
    tmp.write_bytes(data)
    tmp.replace(path)


def download(url, path):
    if not url.startswith("https://"):
        raise ValueError("Expected an HTTPS media URL")
    with urllib.request.urlopen(url, timeout=150) as response:
        save(path, response.read())


def still(path):
    data = path.read_bytes()
    fmt = "png" if data.startswith(b"\x89PNG") else "jpeg"
    return f"data:image/{fmt};base64," + base64.b64encode(data).decode()


def prepare(folder, part, cue):
    image = folder / (part + ".image")
    task = folder / (part + ".task")
    source = folder / (part + ".mp4")
    prompt, movement = art_direction(part, cue)
    if not task.exists() and not source.exists():
        if not image.exists():
            body = dict(model="dola-seedream-5-5-261028", size="2048x1152",
                        watermark=False, response_format="url")
            if part == "chorus":
                body["image"] = still(folder / "verse.image")
            result = ark("images/generations", dict(body, prompt=prompt))
            download(result["data"][0]["url"], image)
        frame = still(image)
        roles = ("first_frame",) if cue["theme"] == "sea" else ("first_frame", "last_frame")
        content = [{"type": "text", "text": movement}] + [
            {"type": "image_url", "image_url": {"url": frame}, "role": role}
            for role in roles]
        job = ark(TASKS, dict(model="dreamina-seedance-2-5-260628", content=content,
                              resolution="720p", duration=7, ratio="adaptive",
                              generate_audio=False, watermark=False))
        save(task, job["id"].encode())
    if not source.exists():
        for _ in range(180):
            result = ark(TASKS + "/" + task.read_text().strip())
            if result["status"] == "succeeded":
                download(result["content"]["video_url"], source)
                break
            if result["status"] not in ("queued", "running"):
                raise SystemExit(f"{part} task {result['status']}. Check ModelArk before retrying.")
            time.sleep(6)
        else:
            raise SystemExit("Task still pending. Run again to resume.")
    return source


def brief(renderer, library, title):
    def analyze(path):
        return json.loads(subprocess.check_output([renderer, path, title, "--motion-brief"]))

    if library.suffix != ".db":
        return analyze(library)
    # Read only one song, without opening the store for writes or recovery.
    with sqlite3.connect(library.resolve().as_uri() + "?mode=ro", uri=True) as db:
        rows = db.execute("SELECT doc FROM presentation WHERE library IN ('Song','SING') "
                          "AND name = ? COLLATE NOCASE", (title,)).fetchall()
    if len(rows) != 1:
        raise SystemExit("Expected one song with this title.")
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf8") as doc:
        json.dump(dict(presentations=[json.loads(rows[0][0])], playlists=[], media_playlists=[],
                       audio_playlists=[], screens=[], looks=[], timers=[], props=[],
                       stage_layouts=[], messages=[]), doc)
        doc.flush()
        return analyze(doc.name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("library", type=Path)
    parser.add_argument("title")
    parser.add_argument("output", type=Path)
    parser.add_argument("--generate", action="store_true")
    parser.add_argument("--renderer", default="target/debug/render_song")
    args = parser.parse_args()
    plan = brief(args.renderer, args.library, args.title)
    cues, slug = plan["cues"], plan["slug"]
    if not slug or not cues:
        parser.error("Song needs a usable title and lyrics")
    parts = {"verse": next((c for c in cues if c["section"] == "verse"), cues[0])}
    high = [c for c in cues if c["section"] in ("chorus", "bridge")]
    if high:
        parts["chorus"] = max(high, key=lambda c: c["energy"])
    cache = args.output / ".motion" / slug
    if args.generate:
        cache.mkdir(parents=True, exist_ok=True)
        # Two preparation runs must not start duplicate paid jobs.
        with (cache / "lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            render(args, parts, slug, cache)
    else:
        render(args, parts, slug, cache)


def visible_motion(path):
    # Sample the finished background alone. Ignore codec noise and a single
    # jump at the loop seam. The viewer should see movement within one line.
    pixels = subprocess.check_output([
        "ffmpeg", "-v", "error", "-threads", "2", "-i", path, "-filter_threads", "1",
        "-vf", "fps=2,scale=160:90:flags=area,format=gray", "-frames:v", "22",
        "-f", "rawvideo", "-",
    ])
    size = 160 * 90
    frames = [pixels[i:i + size] for i in range(0, len(pixels), size)]
    changed = [sum(abs(a - b) > 5 for a, b in zip(first, last)) / size
               for first, last in zip(frames, frames[4:])]
    return bool(changed) and statistics.median(changed) >= 0.03


def render(args, parts, slug, cache):
    for part, cue in parts.items():
        dest = args.output / f"motion-{slug}-{part}.mp4"
        print(dest, cue["theme"], round(cue["energy"], 2),
              "ready" if dest.exists() else "missing", flush=True)
        if dest.exists() or not args.generate:
            continue
        if part == "chorus" and not (cache / "verse.image").exists():
            # The first loop can already be installed on another server.
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i",
                            args.output / f"motion-{slug}-verse.mp4", "-frames:v", "1",
                            "-c:v", "png", "-f", "image2", cache / "verse.image"], check=True)
        source = prepare(cache, part, cue)
        tmp = cache / (part + ".loop.mp4")
        # The model can brighten a few highlights while darkening the refrain
        # overall. Keep the same hues and give paired scenes a consistent lift.
        grade = GRADE
        if "chorus" in parts:
            grade += (",eq=gamma=1.09:saturation=1.1" if part == "chorus"
                      else ",eq=gamma=0.84:saturation=0.95")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-filter_complex_threads", "4",
                        "-i", source, "-filter_complex", grade, "-frames:v", "128", "-an",
                        "-c:v", "libx264", "-threads", "5", "-preset", "slow", "-crf", "17",
                        "-g", "48", "-movflags", "+faststart", tmp], check=True)
        if not visible_motion(tmp):
            raise SystemExit(f"Too little movement in {tmp}. Kept it for review. "
                             "This clip was not installed. No automatic retry.")
        tmp.replace(dest)


if __name__ == "__main__":
    main()
