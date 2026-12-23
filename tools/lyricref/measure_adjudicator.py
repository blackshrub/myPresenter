#!/usr/bin/env python3
"""Measures the Claude adjudicator on the open questions of the lyric-reference test.

    ANTHROPIC_API_KEY=... python3 -I measure_adjudicator.py --lyricref PATH --cases DIR --truth truth.json \
        --model claude-opus-5-6 --out results.json

DIR holds `lyricref song --json` outputs (their open questions are asked) and ready packets
(*.packet.json: held house-rule items, as `lyricref held --dry-run` writes them). truth.json maps
song -> item id -> accept | reject | unsure (the hand verdicts). The key is read by lyricref from the
environment; this script never touches it.
"""
import argparse, glob, json, os, subprocess, time

PRICE = {  # USD per million tokens: input, output, cache write, cache read (claude-api skill, 2026-11-03)
    "claude-opus-5-6": (4.00, 20.00, 5.00, 0.20),
    "claude-sonnet-5-6": (2.00, 10.00, 2.50, 0.10),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lyricref", required=True)
    ap.add_argument("--cases", required=True)
    ap.add_argument("--truth", required=True)
    ap.add_argument("--model", required=True)
    ap.add_argument("--effort", default="medium")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    truth = json.load(open(a.truth))
    calls = []
    for f in sorted(glob.glob(os.path.join(a.cases, "*.json"))):
        name = os.path.basename(f)[:-5]
        if name.endswith(".packet"):
            song = name[:-7]
        else:
            ev = json.load(open(f)).get("evidence", {})
            if not ev.get("questions"):
                continue
            song = ev["song"]
        if song not in truth:
            continue
        t = time.time()
        p = subprocess.run([a.lyricref, "adjudicate", "--evidence", f, "--model", a.model, "--effort", a.effort],
                           capture_output=True, text=True)
        wall = time.time() - t
        try:
            r = json.loads(p.stdout)
        except json.JSONDecodeError:
            r = {"error": (p.stderr or p.stdout)[:300]}
        u = r.get("usage") or {}
        pi, po, pw, pr = PRICE[a.model]
        cost = (u.get("input_tokens", 0) * pi + u.get("output_tokens", 0) * po
                + u.get("cache_creation_input_tokens", 0) * pw + u.get("cache_read_input_tokens", 0) * pr) / 1e6
        got = {v["id"]: v for v in r.get("verdicts") or []}
        items = []
        for iid, want in truth[song].items():
            v = got.get(iid)
            items.append({"id": iid, "truth": want, "decision": v and v["decision"], "confidence": v and v["confidence"],
                          "meaning": v and v["meaning"], "reason": v and v["reason"]})
        calls.append({"song": song, "items": items, "usage": u, "cost": cost, "latency_ms": r.get("latency_ms"),
                      "wall_s": round(wall, 2), "error": r.get("error")})
        print(song, f"{wall:.1f}s", f"${cost:.4f}", r.get("error") or "", flush=True)
    json.dump({"model": a.model, "effort": a.effort, "calls": calls}, open(a.out, "w"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
