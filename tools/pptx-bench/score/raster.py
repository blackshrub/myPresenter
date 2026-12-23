"""Rasterises every page of a PDF to 1920x1080 PNGs with pdfium or MuPDF and times it.
Usage: raster.py <pdf> <out_dir> [pdfium|mupdf]"""
import sys, time, json
from pathlib import Path
pdf, out = Path(sys.argv[1]), Path(sys.argv[2])
engine = sys.argv[3] if len(sys.argv) > 3 else "pdfium"
out.mkdir(parents=True, exist_ok=True)
t0 = time.perf_counter()
times = []
if engine == "pdfium":
    import pypdfium2 as pdfium
    doc = pdfium.PdfDocument(str(pdf))
    for i in range(len(doc)):
        t = time.perf_counter()
        page = doc[i]
        w, h = page.get_size()
        bm = page.render(scale=1920 / w, may_draw_forms=False)
        times.append(time.perf_counter() - t)
        img = bm.to_pil().convert("RGB")
        if img.size != (1920, 1080):
            img = img.resize((1920, 1080))
        img.save(out / f"{i + 1:03}.png")
else:
    import pymupdf
    doc = pymupdf.open(str(pdf))
    for i, page in enumerate(doc):
        t = time.perf_counter()
        z = 1920 / page.rect.width
        pix = page.get_pixmap(matrix=pymupdf.Matrix(z, z), alpha=False)
        times.append(time.perf_counter() - t)
        from PIL import Image
        img = Image.frombytes("RGB", (pix.width, pix.height), pix.samples)
        if img.size != (1920, 1080):
            img = img.resize((1920, 1080))
        img.save(out / f"{i + 1:03}.png")
print(json.dumps({"pdf": str(pdf), "engine": engine, "pages": len(times), "render_ms_total": round(sum(times) * 1e3, 1), "render_ms_per_page": round(sum(times) * 1e3 / max(1, len(times)), 1), "open_and_render_s": round(time.perf_counter() - t0, 3)}))
