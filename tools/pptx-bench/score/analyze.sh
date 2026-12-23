#!/bin/bash
# Scores every candidate against PowerPoint's own picture. $1 = unpacked pptx-bench artifact.
set -u
# Run from the research folder that holds png/ (LibreOffice and OnlyOffice pictures) and results/.
A=$1; R=${PPTX_RESEARCH:-$PWD}; PY="${PYTHON:-python3} -I"; S=$(dirname "$0"); HB=${PDF_BENCH:-pdf-bench}
cd $R
# PDF route: PowerPoint's own PDF through three rasterizers on this server
for d in church30 speaker-embedded speaker-missing; do
  [ -f $A/pp/$d.pdf ] || continue
  for e in pdfium mupdf; do $PY $S/raster.py $A/pp/$d.pdf png/pp-pdf-$e/$d $e > png/pp-pdf-$e-$d.time.json; done
  $HB $A/pp/$d.pdf png/pp-pdf-hayro-tmp/$d > png/pp-pdf-hayro-$d.time.txt && mkdir -p png/pp-pdf-hayro && mv png/pp-pdf-hayro-tmp/$d/hayro png/pp-pdf-hayro/$d
done
score() { $PY $S/compare.py "$1" "$2" "$3"; }
{
for d in church30; do
  ref=$A/pp/$d
  score $ref png/pp-pdf-pdfium/$d "$d | PowerPoint PDF, pdfium"
  score $ref png/pp-pdf-mupdf/$d "$d | PowerPoint PDF, MuPDF"
  score $ref png/pp-pdf-hayro/$d "$d | PowerPoint PDF, hayro"
  score $ref $A/winrt/$d "$d | PowerPoint PDF, Windows.Data.Pdf"
  score $ref png/lo-author/$d "$d | LibreOffice 26.8, fonts it can find"
  score $ref png/lo-bare/$d "$d | LibreOffice 26.8, no extra fonts"
  score $ref png/oo-author/$d "$d | OnlyOffice 10 x2t, fonts it can find"
  score $ref $A/own/$d/own "$d | own renderer, PC fonts"
  score $ref $A/own/$d.pp/own "$d | own renderer, PC fonts, PowerPoint-saved deck"
done
ref=$A/pp/speaker-embedded
score $ref $A/pp/speaker-missing "speaker | PowerPoint, fonts not embedded (today's picture import)"
score $ref png/pp-pdf-pdfium/speaker-embedded "speaker | speaker's PDF, pdfium"
score $ref png/lo-bare/speaker-embedded "speaker | LibreOffice 26.8, fonts embedded"
score $ref png/lo-bare/speaker-missing "speaker | LibreOffice 26.8, fonts missing"
score $ref png/lo-author/speaker-missing "speaker | LibreOffice 26.8, fonts installed"
score $ref png/oo-bare/speaker-embedded "speaker | OnlyOffice 10, fonts embedded"
score $ref png/oo-author/speaker-missing "speaker | OnlyOffice 10, fonts installed"
score $ref $A/own/speaker-embedded/own "speaker | own renderer, fonts embedded"
score $ref $A/own/speaker-embedded.pp/own "speaker | own renderer, PowerPoint-saved deck"
score $ref $A/own/speaker-missing/own "speaker | own renderer, fonts missing"
} > results/scores.jsonl
cat results/scores.jsonl | python3 -c "
import json,sys
for l in sys.stdin:
    d=json.loads(l)
    if d.get('slides'): print(f\"{d['label']:<70} n={d['slides']:>2} ssim {d['ssim_mean']:.3f} (min {d['ssim_min']:.3f})  changed {d['changed_mean_pct']:5.2f}%  moved {d['moved_mean_pct']:5.2f}% (max {d['moved_max_pct']:5.2f}%)\")
    else: print(d['label'], 'no images')"
