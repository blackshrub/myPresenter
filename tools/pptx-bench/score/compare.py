"""Per-slide fidelity of a candidate against a reference: SSIM on luminance and the share of
pixels whose colour differs by more than 40/255 in any channel. Usage: compare.py <ref dir> <cand dir> [label]"""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
from skimage.metrics import structural_similarity as ssim
ref, cand = Path(sys.argv[1]), Path(sys.argv[2])
label = sys.argv[3] if len(sys.argv) > 3 else str(cand)
rows = []
for r in sorted(ref.glob("[0-9][0-9][0-9].png")):
    c = cand / r.name
    if not c.exists():
        continue
    ia, ib = Image.open(r).convert("RGB").resize((1920, 1080)), Image.open(c).convert("RGB").resize((1920, 1080))
    a, b = np.asarray(ia, dtype=np.int16), np.asarray(ib, dtype=np.int16)
    # anti-aliasing differs between any two rasterizers; a 2 px blur removes it, a moved line stays
    ba = np.asarray(ia.filter(ImageFilter.GaussianBlur(2)), dtype=np.int16)
    bb = np.asarray(ib.filter(ImageFilter.GaussianBlur(2)), dtype=np.int16)
    moved = float((np.abs(ba - bb).max(axis=2) > 40).mean())
    la = (a @ [299, 587, 114]) / 1000
    lb = (b @ [299, 587, 114]) / 1000
    s = ssim(la, lb, data_range=255)
    changed = float((np.abs(a - b).max(axis=2) > 40).mean())
    rows.append({"slide": int(r.stem), "ssim": round(float(s), 4), "changed": round(changed * 100, 2), "moved": round(moved * 100, 2)})
if rows:
    out = {"label": label, "slides": len(rows), "ssim_mean": round(float(np.mean([x["ssim"] for x in rows])), 4), "ssim_min": min(x["ssim"] for x in rows), "changed_mean_pct": round(float(np.mean([x["changed"] for x in rows])), 2), "changed_max_pct": max(x["changed"] for x in rows), "moved_mean_pct": round(float(np.mean([x["moved"] for x in rows])), 2), "moved_max_pct": max(x["moved"] for x in rows), "worst": sorted(rows, key=lambda x: x["ssim"])[:3]}
else:
    out = {"label": label, "slides": 0}
print(json.dumps(out))
