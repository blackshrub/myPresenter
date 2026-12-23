"""Contact sheet: rows are candidate PNG dirs, columns are slide numbers. Usage: sheet.py out.png "1,2,3" label=dir ..."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw
out, cols = sys.argv[1], [int(c) for c in sys.argv[2].split(",")]
rows = [a.split("=", 1) for a in sys.argv[3:]]
tw, th, lw = 384, 216, 150
sheet = Image.new("RGB", (lw + tw * len(cols), th * len(rows)), "white")
d = ImageDraw.Draw(sheet)
for r, (label, folder) in enumerate(rows):
    d.text((6, r * th + th // 2), label, fill="black")
    for c, n in enumerate(cols):
        p = Path(folder) / f"{n:03}.png"
        if p.exists():
            sheet.paste(Image.open(p).convert("RGB").resize((tw, th)), (lw + c * tw, r * th))
sheet.save(out)
