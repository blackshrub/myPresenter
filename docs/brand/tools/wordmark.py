#!/usr/bin/env python3
"""Outlines the three wordmarks from their OFL typefaces, spaced optically, into
directions/<dir>/wordmark.json (SVG path data in font units, y down, baseline at y=0).

Usage: python3 docs/brand/tools/wordmark.py <fonts-dir>
The fonts (all SIL OFL 1.1) come from github.com/google/fonts (ofl/hostgrotesk,
ofl/plusjakartasans, ofl/literata); file names are in DIRECTIONS below.

Spacing: every pair gets the same white area inside the x-height band, with each side's
depth clamped (the area method of optical kerning, as in HT Letterspacer), then the
hand corrections in `kern` are added. Run it again after changing any value here.
"""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools.pens.basePen import BasePen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

HERE = Path(__file__).resolve().parent.parent
DIRECTIONS = {
    'a-cue': {'runs': [('HostGrotesk[wght].ttf', {'wght': 640}, 'myPresenter')], 'tight': 0.94, 'kern': {}},
    'b-banner': {'runs': [('PlusJakartaSans[wght].ttf', {'wght': 720}, 'myPresenter')], 'tight': 0.92, 'kern': {}},
    'c-wall': {'runs': [('Literata-Italic[opsz,wght].ttf', {'opsz': 72, 'wght': 460}, 'my'),
                        ('Literata[opsz,wght].ttf', {'opsz': 72, 'wght': 620}, 'Presenter')], 'tight': 0.96, 'kern': {}},
}
SCALE = 0.5   # raster pixels per font unit for the spacing measurement


class FlattenPen(BasePen):
    """Collects contours as polylines (curves sampled), for rasterising."""
    def __init__(self, glyphset):
        super().__init__(glyphset); self.polys = []; self.cur = []
    def _moveTo(self, p): self.cur = [p]
    def _lineTo(self, p): self.cur.append(p)
    def _curveToOne(self, a, b, c):
        p0 = self.cur[-1]
        for t in np.linspace(0, 1, 12)[1:]:
            u = 1 - t
            self.cur.append(tuple(u**3*np.array(p0) + 3*u*u*t*np.array(a) + 3*u*t*t*np.array(b) + t**3*np.array(c)))
    def _qCurveToOne(self, a, b):
        p0 = self.cur[-1]
        for t in np.linspace(0, 1, 10)[1:]:
            u = 1 - t
            self.cur.append(tuple(u*u*np.array(p0) + 2*u*t*np.array(a) + t*t*np.array(b)))
    def _closePath(self):
        if len(self.cur) > 2: self.polys.append(self.cur)
        self.cur = []
    _endPath = _closePath


def glyphs_for(font_path, loc, text):
    font = instancer.instantiateVariableFont(TTFont(font_path), loc)
    gs, cmap, hmtx = font.getGlyphSet(), font.getBestCmap(), font['hmtx']
    os2 = font['OS/2']
    out = []
    for ch in text:
        name = cmap[ord(ch)]
        fp = FlattenPen(gs); gs[name].draw(fp)
        out.append({'ch': ch, 'name': name, 'adv': hmtx[name][0], 'glyph': gs[name], 'polys': fp.polys})
    return out, {'xh': os2.sxHeight, 'cap': os2.sCapHeight, 'upm': font['head'].unitsPerEm}


def profile(g, zone, side):
    """Per scanline in zone (font units, y up): leftmost or rightmost ink x, or None."""
    lo, hi = zone
    w = int((max([p[0] for poly in g['polys'] for p in poly] + [g['adv']]) + 400) * SCALE)
    h = int((hi - lo) * SCALE) + 1
    img = Image.new('1', (w, h), 0); d = ImageDraw.Draw(img)
    for poly in g['polys']:
        d.polygon([((x + 200) * SCALE, (hi - y) * SCALE) for x, y in poly], fill=1)
    # even-odd is wrong for counters but we only need outer extremes per row, so fill is fine
    a = np.array(img)
    rows = []
    for r in a:
        idx = np.nonzero(r)[0]
        rows.append(None if idx.size == 0 else ((idx[-1] if side == 'right' else idx[0]) / SCALE - 200))
    return rows


def space(glyphs, zone, tight, depth, kern):
    """Origins so every pair encloses the same clamped white area in the zone."""
    prof = [(profile(g, zone, 'left'), profile(g, zone, 'right')) for g in glyphs]
    def extremes(i):
        L = [v for v in prof[i][0] if v is not None]; R = [v for v in prof[i][1] if v is not None]
        return min(L), max(R)
    def mean_depth(i, side):
        lo, hi = extremes(i)
        vals = prof[i][0] if side == 'left' else prof[i][1]
        return float(np.mean([depth if v is None else min(depth, (v - lo) if side == 'left' else (hi - v)) for v in vals]))
    # target: the white area the font itself puts between n|n, tightened for display
    target = None
    for i, g in enumerate(glyphs):
        if g['ch'] == 'n':
            lo, hi = extremes(i)
            target = ((g['adv'] - hi) + lo + mean_depth(i, 'right') + mean_depth(i, 'left')) * tight; break
    origins = [0.0]
    for i in range(1, len(glyphs)):
        _, hiL = extremes(i - 1); loR, _ = extremes(i)
        gap = target - mean_depth(i - 1, 'right') - mean_depth(i, 'left')
        pair = glyphs[i - 1]['ch'] + glyphs[i]['ch']
        origins.append(origins[-1] + hiL + gap + kern.get(pair, 0) - loR)
    return origins


def main(fonts_dir):
    for key, spec in DIRECTIONS.items():
        glyphs, metrics = [], None
        for fname, loc, text in spec['runs']:
            gl, m = glyphs_for(Path(fonts_dir) / fname, loc, text)
            glyphs += gl; metrics = metrics or m
        zone = (0, metrics['xh'])
        origins = space(glyphs, zone, spec['tight'], 0.15 * metrics['xh'], spec['kern'])
        sp, per = SVGPathPen(None), []
        for g, x in zip(glyphs, origins):
            g['glyph'].draw(TransformPen(sp, (1, 0, 0, -1, x, 0)))   # y down, baseline at 0
            one = SVGPathPen(None); g['glyph'].draw(TransformPen(one, (1, 0, 0, -1, x, 0)))
            per.append(one.getCommands())   # one path per letter, for letter-by-letter motion
        xs = [p[0] + x for g, x in zip(glyphs, origins) for poly in g['polys'] for p in poly]
        ys = [-p[1] for g in glyphs for poly in g['polys'] for p in poly]
        out = {'d': sp.getCommands(), 'xMin': round(float(min(xs)), 1), 'xMax': round(max(xs), 1), 'yMin': round(min(ys), 1),
               'yMax': round(max(ys), 1), 'xHeight': metrics['xh'], 'capHeight': metrics['cap'],
               'origins': [round(float(o), 1) for o in origins], 'glyphs': per, 'runs': [[f, l, t] for f, l, t in spec['runs']]}
        (HERE / 'directions' / key / 'wordmark.json').write_text(json.dumps(out, indent=1))
        print(key, 'width', round(out['xMax'] - out['xMin']), 'origins', out['origins'])


if __name__ == '__main__':
    main(sys.argv[1])
