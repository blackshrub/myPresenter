"""Reflow between two decks as PowerPoint laid them out (powerpoint.json): per text box, line count and
line breaks. Usage: reflow.py <powerpoint.json> <deck a> <deck b>"""
import json, sys
pp = json.load(open(sys.argv[1], encoding="utf-8-sig"))
decks = {d["deck"]: d for d in pp["decks"]}
a, b = decks[sys.argv[2]], decks[sys.argv[3]]
boxes = changed_breaks = more_lines = 0
dy = []
for sa, sb in zip(a["per_slide"], b["per_slide"]):
    for ha, hb in zip(sa["shapes"], sb["shapes"]):
        la, lb = ha["lines"], hb["lines"]
        if not la:
            continue
        boxes += 1
        if [l["text"] for l in la] != [l["text"] for l in lb]:
            changed_breaks += 1
        if len(lb) != len(la):
            more_lines += 1
        dy += [abs(x["top"] - y["top"]) for x, y in zip(la, lb)]
        if [l["text"] for l in la] != [l["text"] for l in lb]:
            print(f"slide {sa['n']} {ha['name']}: {len(la)} -> {len(lb)} lines | {la[0]['text'][:40]!r} -> {lb[0]['text'][:40]!r}")
print(json.dumps({"boxes": boxes, "line_breaks_changed": changed_breaks, "line_count_changed": more_lines, "mean_line_move_pt": round(sum(dy) / max(1, len(dy)), 1), "max_line_move_pt": round(max(dy or [0]), 1)}))
