"""How much of each slide's text a PDF's text layer gives back, verbatim after whitespace folding.
Usage: pdf_text.py <pdf> <pptx_check report.json>"""
import json, re, sys, time
import pypdfium2 as pdfium
fold = lambda s: re.sub(r"\s+", " ", s.replace("­", "")).strip()
doc = pdfium.PdfDocument(sys.argv[1])
rep = json.load(open(sys.argv[2]))
found = total = 0
misses = []
t = time.perf_counter()
pages = [fold(doc[i].get_textpage().get_text_bounded()) for i in range(len(doc))]
ms = (time.perf_counter() - t) * 1e3
for s in rep["per_slide"]:
    page = pages[s["n"] - 1] if s["n"] - 1 < len(pages) else ""
    for p in s["paragraphs"]:
        total += 1
        if fold(p) in page:
            found += 1
        elif len(misses) < 3:
            misses.append((s["n"], p[:60], page[:120]))
print(json.dumps({"pdf": sys.argv[1], "paragraphs": total, "verbatim": found, "text_ms": round(ms, 1), "misses": misses}, ensure_ascii=False))
