"""Reflow between two PDFs of the same deck (fonts installed vs missing): per slide the text lines,
how many changed their break, how many lines were added, and how far lines moved.
Usage: pdf_reflow.py <reference pdf> <candidate pdf>"""
import json, sys
import pymupdf

def lines(page):
    out = []
    for b in page.get_text("dict")["blocks"]:
        for l in b.get("lines", []):
            t = "".join(s["text"] for s in l["spans"]).strip()
            if t:
                out.append((t, l["bbox"]))
    return out

a, b = pymupdf.open(sys.argv[1]), pymupdf.open(sys.argv[2])
slides = changed_slides = more_lines = 0
breaks = total = 0
moves = []
for pa, pb in zip(a, b):
    la, lb = lines(pa), lines(pb)
    slides += 1
    ta, tb = [t for t, _ in la], [t for t, _ in lb]
    total += len(ta)
    breaks += sum(1 for t in ta if t not in tb)
    if ta != tb:
        changed_slides += 1
    more_lines += max(0, len(tb) - len(ta))
    # vertical move of lines whose text stayed the same; points, 72 per inch (slide is 960 x 540)
    for t, box in la:
        m = [bx for tt, bx in lb if tt == t]
        if m:
            moves.append(abs(m[0][1] - box[1]))
print(json.dumps({"slides": slides, "slides_with_new_breaks": changed_slides, "lines": total, "lines_broken_differently": breaks, "extra_lines": more_lines, "same_lines_moved_mean_pt": round(sum(moves) / max(1, len(moves)), 1), "same_lines_moved_max_pt": round(max(moves or [0]), 1)}))
