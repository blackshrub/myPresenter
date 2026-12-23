#!/usr/bin/env python3
"""Measurement behind docs/text/lyric-references.md: every song in a list against LRCLIB,
kidung.co, web consensus (through the lyricref tool) and LyricFind's public search.

    python3 -I measure.py --library library.json --songs names.txt --out DIR [--lyricref PATH]

names.txt: one presentation name per line (a tab-separated "date<TAB>library<TAB>name" line
works too). DIR receives one JSON per song and summary.json; it holds lyric fragments, so keep it
out of git. LyricFind: only its public search, which returns the title, artist and the first
lines (snippet); its lyric pages are behind a bot filter and its terms reserve text and data
mining, so full texts are not fetched.
"""
import argparse, json, os, subprocess, sys, tempfile, time, urllib.parse, urllib.request

UA = "myPresenter-lyricref/0.1 (church lyrics check; https://github.com/blackshrub/myPresenter)"


def lyricfind(title, cache):
    url = "https://lyrics.lyricfind.com/api/v1/search?" + urllib.parse.urlencode(
        {"reqtype": "default", "searchtype": "track", "all": title, "alltracks": "no",
         "limit": 10, "output": "json", "territory": "ID", "useragent": UA})
    os.makedirs(cache, exist_ok=True)
    path = os.path.join(cache, "lf-" + urllib.parse.quote(title, safe="")[:150] + ".json")
    if os.path.exists(path):
        return json.load(open(path))
    time.sleep(1)
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=25) as r:
            data = json.load(r)
    except Exception as e:  # noqa: BLE001 - record and go on
        return {"error": str(e)}
    json.dump(data, open(path, "w"))
    return data


def run(cmd):
    t = time.time()
    p = subprocess.run(cmd, capture_output=True, text=True)
    return (json.loads(p.stdout) if p.returncode == 0 and p.stdout.strip() else {"error": p.stderr.strip()}), time.time() - t


def song_text(library, name):
    for p in library["presentations"]:
        if p["name"].strip() == name.strip():
            return "\n\n".join(
                "\n".join(e.get("text", "") for s in g["slides"] for e in s["elements"] if e.get("type") == "text")
                for g in p["groups"])
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--library", required=True)
    ap.add_argument("--songs", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--lyricref", default="lyricref")
    ap.add_argument("--searx", default="http://127.0.0.1:8889")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    lib = json.load(open(a.library))
    names = [l.rstrip("\n").split("\t")[-1] for l in open(a.songs) if l.strip()]
    summary = []
    for name in names:
        if name.strip().lower() == "contoh":
            continue  # an example slide, not a song
        res = {"name": name}
        base = [a.lyricref, "song", name, "--library", a.library, "--json", "--searx", a.searx]
        for src in ["lrclib", "kidung", "web"]:
            out, secs = run(base + ["--source", src])
            res[src] = out.get("sources", {}).get(src, out)
            res[src + "_seconds"] = round(secs, 2)
            for k in ("title", "english", "words", "groups", "translation_lines"):
                if k in out:
                    res[k] = out[k]
        # LyricFind: the snippet (first lines) of each hit, aligned the other way round: how much
        # of the snippet our song holds
        lf = lyricfind(res.get("title", name), os.path.join(a.out, "cache"))
        ours = song_text(lib, name) or ""
        hits = []
        with tempfile.TemporaryDirectory() as d:
            o = os.path.join(d, "ours.txt")
            open(o, "w").write(ours)
            for t in lf.get("tracks", [])[:10]:
                sn = os.path.join(d, "snippet.txt")
                snip = t.get("snippet", "")
                if snip.endswith("..."):  # cut mid-word: drop the last, partial word
                    snip = snip[:-3].rsplit(None, 1)[0] if snip[:-3].split() else ""
                open(sn, "w").write(snip)
                cmp, _ = run([a.lyricref, "compare", "--ours", sn, "--ref", o, "--json"])
                ref = (cmp.get("refs") or [{}])[0]
                hits.append({"title": t.get("title"), "artist": t.get("artist", {}).get("name"),
                             "language": t.get("language"), "url": t.get("lyricfind_url"),
                             "snippet_agree": round(ref.get("similarity", 0), 3),
                             "snippet_hunks": ref.get("hunks", [])})
        hits.sort(key=lambda h: -h["snippet_agree"])
        res["lyricfind"] = {"hits": len(lf.get("tracks", [])), "best": hits[0] if hits else None,
                            "error": lf.get("error")}
        json.dump(res, open(os.path.join(a.out, name.replace("/", "_") + ".json"), "w"), ensure_ascii=False, indent=1)
        summary.append(res)
        print(name, "|", *(f"{s}={round((res[s].get('best') or {}).get('similarity', 0), 2)}" for s in ["lrclib", "kidung"]),
              f"web={len(res['web'].get('pages', []))}p/{len(res['web'].get('consensus', []))}d",
              f"lf={hits[0]['snippet_agree'] if hits else 0}", file=sys.stderr, flush=True)
    json.dump(summary, open(os.path.join(a.out, "summary.json"), "w"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
