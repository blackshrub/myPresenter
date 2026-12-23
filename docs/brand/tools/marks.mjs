#!/usr/bin/env node
// Builds every SVG master of the three brand directions from the geometry below.
// All marks sit on a 48-unit grid (Microsoft's icon grid); small icon sizes (16, 20, 24, 32 px)
// are drawn again on their own pixel grid so their horizontal edges land on whole pixels.
// Wordmarks come from directions/<dir>/wordmark.json (tools/wordmark.py).
// Usage: node docs/brand/tools/marks.mjs
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const f = (n) => +n.toFixed(3);

/** Polygon with each corner rounded by a tangent arc of radius r[i] (y down, either winding). */
export function rounded(pts, r) {
  const n = pts.length, rs = Array.isArray(r) ? r : pts.map(() => r);
  const seg = [];
  for (let i = 0; i < n; i++) {
    const p0 = pts[(i + n - 1) % n], p1 = pts[i], p2 = pts[(i + 1) % n];
    const u1 = norm([p0[0] - p1[0], p0[1] - p1[1]]), u2 = norm([p2[0] - p1[0], p2[1] - p1[1]]);
    const theta = Math.acos(Math.max(-1, Math.min(1, u1[0] * u2[0] + u1[1] * u2[1])));
    const ri = rs[i];
    if (!ri) { seg.push({ a: p1, b: p1, r: 0 }); continue; }
    const d = ri / Math.tan(theta / 2);
    const cross = (p1[0] - p0[0]) * (p2[1] - p1[1]) - (p1[1] - p0[1]) * (p2[0] - p1[0]);
    seg.push({ a: [p1[0] + u1[0] * d, p1[1] + u1[1] * d], b: [p1[0] + u2[0] * d, p1[1] + u2[1] * d], r: ri, sweep: cross > 0 ? 1 : 0 });
  }
  let d = `M${f(seg[0].b[0])} ${f(seg[0].b[1])}`;
  for (let i = 1; i <= n; i++) {
    const s = seg[i % n];
    d += `L${f(s.a[0])} ${f(s.a[1])}`;
    if (s.r) d += `A${s.r} ${s.r} 0 0 ${s.sweep} ${f(s.b[0])} ${f(s.b[1])}`;
  }
  return d + 'Z';
}
function norm([x, y]) { const l = Math.hypot(x, y); return [x / l, y / l]; }
const rect = (x0, y0, x1, y1, r = 0) => rounded([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], r);
/** Pill-ended bar: square left end, round right end (a line of text starting at a margin). */
const slot = (x0, y0, x1, y1) => { const r = (y1 - y0) / 2; return `M${f(x0)} ${f(y0)}H${f(x1 - r)}A${r} ${r} 0 0 1 ${f(x1 - r)} ${f(y1)}H${f(x0)}Z`; };

// ---------- A · Cue: a play triangle cut into three lines of words ----------
// Triangle apexes (x0,y0) (x0+w,cy) (x0,y0+h); three bands of height b with gaps g; h = 3b + 2g.
function cue({ x0, y0, w, b, g, rApex = 2, rCut = 0.8 }) {
  const h = 3 * b + 2 * g, cy = y0 + h / 2;
  const top = (y) => x0 + ((y - y0) * w) / (h / 2), bot = (y) => x0 + ((y0 + h - y) * w) / (h / 2);
  const y1 = y0 + b, y2 = y1 + g, y3 = y2 + b, y4 = y3 + g;
  return [
    rounded([[x0, y0], [top(y1), y1], [x0, y1]], [rApex, rCut, rCut]),
    rounded([[x0, y2], [top(y2), y2], [x0 + w, cy], [bot(y3), y3], [x0, y3]], [rCut, rCut, rApex, rCut, rCut]),
    rounded([[x0, y4], [bot(y4), y4], [x0, y0 + h]], [rCut, rCut, rApex]),
  ].join('');
}

// ---------- B · Banner: a raised panel on its pole, the counter is a line of words ----------
// Pole x [px0,px1], y [top,bottom]; panel to x panelR, down to panelB; slot y [sy0,sy1] to x sx1.
function banner({ px0, px1, top, bottom, panelR, panelB, sy0, sy1, sx1, rPanel, rSmall = 2, rIn = 1 }) {
  const outer = rounded([[px0, top], [panelR, top], [panelR, panelB], [px1, panelB], [px1, bottom], [px0, bottom]],
    [rSmall, rPanel, rPanel, rIn, rSmall, rSmall]);
  return outer + slot(px1, sy0, sx1, sy1);
}

// ---------- C · Wall: the screen wall of the room, seen from the seats, two lines of words ----------
// Projective map of the unit square onto the trapezoid; lines are centred in wall space.
function homography(q) {
  // q: [[x,y] for (0,0),(1,0),(1,1),(0,1)] -> function (u,v) -> [x,y]  (Heckbert's square-to-quad)
  const [[x0, y0], [x1, y1], [x2, y2], [x3, y3]] = q;
  const sx = x0 - x1 + x2 - x3, sy = y0 - y1 + y2 - y3;
  const dx1 = x1 - x2, dx2 = x3 - x2, dy1 = y1 - y2, dy2 = y3 - y2;
  const den = dx1 * dy2 - dx2 * dy1;
  const g = (sx * dy2 - dx2 * sy) / den, h = (dx1 * sy - sx * dy1) / den;
  const a = x1 - x0 + g * x1, b = x3 - x0 + h * x3, c = x0, d = y1 - y0 + g * y1, e = y3 - y0 + h * y3, ff = y0;
  return (u, v) => { const w = g * u + h * v + 1; return [(a * u + b * v + c) / w, (d * u + e * v + ff) / w]; };
}
function wall({ lx, ly0, ly1, rx, ry0, ry1, lines = [], flat = [], r = 1.2 }) {
  const q = [[lx, ly0], [rx, ry0], [rx, ry1], [lx, ly1]];
  const H = homography(q);
  // `flat`: at 16-24 px the lines are drawn level on whole pixels instead of in perspective
  return rounded(q, r) + lines.map(([u0, u1, v0, v1]) => rounded([H(u0, v0), H(u1, v0), H(u1, v1), H(u0, v1)], 0)).join('')
    + flat.map(([x0, x1, y0, y1]) => rect(x0, y0, x1, y1)).join('');
}
const LINES = [[0.15, 0.85, 0.38, 0.50], [0.27, 0.73, 0.60, 0.72]];

// ---------- Directions ----------
const D = {
  'a-cue': {
    name: 'Cue',
    // master mark (no plate): triangle 33 x 36 on the 48 grid, nudged right so it looks centred
    mark: cue({ x0: 10, y0: 6, w: 33, b: 10, g: 3 }),
    markBox: [10, 6, 43, 42],
    // app icon: graphite plate, the mark at 24 units tall; per-size pixel drawings below
    icon: (s) => ({
      48: { plate: [3, 3, 45, 45, 9.5], glyph: cue({ x0: 15, y0: 12, w: 22, b: 20 / 3, g: 2, rApex: 1.4, rCut: 0.5 }) },
      36: { plate: [2, 2, 34, 34, 7], glyph: cue({ x0: 11, y0: 8, w: 17.4, b: 5, g: 2, rApex: 0.8, rCut: 0 }) },
      32: { plate: [2, 2, 30, 30, 6], glyph: cue({ x0: 10, y0: 8, w: 14.7, b: 4, g: 2, rApex: 0.8, rCut: 0 }) },
      30: { plate: [1, 1, 29, 29, 6], glyph: cue({ x0: 10, y0: 8, w: 12.8, b: 4, g: 1, rApex: 0.6, rCut: 0 }) },
      24: { plate: [1, 1, 23, 23, 4.5], glyph: cue({ x0: 7, y0: 5, w: 12.8, b: 4, g: 1, rApex: 0.5, rCut: 0 }) },
      20: { plate: [1, 1, 19, 19, 4], glyph: cue({ x0: 6, y0: 4, w: 10, b: 3, g: 1, rApex: 0.4, rCut: 0 }) },
      16: { plate: [1, 1, 15, 15, 3], glyph: cue({ x0: 5, y0: 4, w: 7.3, b: 2, g: 1, rApex: 0, rCut: 0 }) },
    }[s]),
    colors: {
      dark: { mark: '#f2f2f2', word: '#f2f2f2' }, light: { mark: '#141414', word: '#141414' },
      plate: ['#3a3a3a', '#141414'], glyph: '#f7f7f7',
    },
    lockup: { markH: 1.62, gapH: 0.42, stackMarkH: 2.6, stackGap: 0.62, optical: 2.75 },
    ui: { 16: cue({ x0: 1, y0: 0, w: 14.7, b: 4, g: 2, rApex: 0.6, rCut: 0 }), 20: cue({ x0: 1.5, y0: 0, w: 17.4, b: 5, g: 2, rApex: 0.8, rCut: 0 }) },
  },
  'b-banner': {
    name: 'Banner',
    mark: banner({ px0: 10, px1: 18, top: 6, bottom: 43, panelR: 40, panelB: 30, sy0: 16, sy1: 20, sx1: 33, rPanel: 6 }),
    markBox: [10, 6, 40, 43],
    icon: (s) => ({
      48: { glyph: banner({ px0: 10, px1: 18, top: 5, bottom: 43, panelR: 40, panelB: 29.5, sy0: 15.5, sy1: 19.5, sx1: 33, rPanel: 6 }) },
      36: { glyph: banner({ px0: 7, px1: 13, top: 4, bottom: 32, panelR: 30, panelB: 23, sy0: 12, sy1: 15, sx1: 25, rPanel: 4.5, rSmall: 1, rIn: 0.5 }) },
      32: { glyph: banner({ px0: 7, px1: 12, top: 4, bottom: 29, panelR: 27, panelB: 21, sy0: 11, sy1: 14, sx1: 22, rPanel: 4, rSmall: 1, rIn: 0.5 }) },
      30: { glyph: banner({ px0: 6, px1: 11, top: 3, bottom: 27, panelR: 25, panelB: 18, sy0: 9, sy1: 12, sx1: 21, rPanel: 4, rSmall: 1, rIn: 0.5 }) },
      24: { glyph: banner({ px0: 5, px1: 9, top: 3, bottom: 22, panelR: 20, panelB: 15, sy0: 8, sy1: 10, sx1: 16, rPanel: 3, rSmall: 0.5, rIn: 0 }) },
      20: { glyph: banner({ px0: 4, px1: 8, top: 2, bottom: 18, panelR: 17, panelB: 12, sy0: 6, sy1: 8, sx1: 14, rPanel: 2.5, rSmall: 0.5, rIn: 0 }) },
      16: { glyph: banner({ px0: 3, px1: 6, top: 2, bottom: 15, panelR: 14, panelB: 10, sy0: 5, sy1: 7, sx1: 11, rPanel: 2, rSmall: 0, rIn: 0 }) },
    }[s]),
    colors: {
      // Banner violet oklch(0.58 0.20 300) #8f54dc; gradient ends oklch(0.61 0.20 305) #a05ae1 and oklch(0.55 0.21 300)
      // #8747d7: both ends pass 3:1 on the light (#f3f3f3) and the dark (#202020) taskbar, so every point between does
      violet: '#8f54dc', grad: ['#a05ae1', '#8747d7'],
      dark: { mark: 'url(#g)', word: '#f2f2f2' }, light: { mark: 'url(#g)', word: '#16121d' },
    },
    lockup: { markH: 1.5, gapH: 0.36, stackMarkH: 2.4, stackGap: 0.58, optical: 0.9 },
    ui: { 16: banner({ px0: 2, px1: 6, top: 0, bottom: 16, panelR: 15, panelB: 10, sy0: 4, sy1: 6, sx1: 12, rPanel: 2.5, rSmall: 0.5, rIn: 0 }),
          20: banner({ px0: 2, px1: 7, top: 0, bottom: 20, panelR: 18, panelB: 12, sy0: 5, sy1: 7, sx1: 15, rPanel: 3, rSmall: 0.5, rIn: 0 }) },
  },
  'c-wall': {
    name: 'Wall',
    mark: wall({ lx: 5, ly0: 11, ly1: 37, rx: 43, ry0: 5, ry1: 43, lines: LINES, r: 1.5 }),
    markBox: [5, 5, 43, 43],
    icon: (s) => ({
      48: { plate: [3, 3, 45, 45, 9.5], glyph: wall({ lx: 10, ly0: 14, ly1: 34, rx: 38, ry0: 9.5, ry1: 38.5, lines: LINES, r: 1 }) },
      32: { plate: [2, 2, 30, 30, 6], glyph: wall({ lx: 7, ly0: 10, ly1: 22, rx: 25, ry0: 6, ry1: 26, lines: LINES, r: 0.5 }) },
      36: { plate: [2, 2, 34, 34, 7], glyph: wall({ lx: 8, ly0: 11, ly1: 25, rx: 28, ry0: 7, ry1: 29, lines: LINES, r: 0.6 }) },
      30: { plate: [1, 1, 29, 29, 6], glyph: wall({ lx: 6, ly0: 9, ly1: 21, rx: 24, ry0: 6, ry1: 24, lines: LINES, r: 0.5 }) },
      24: { plate: [1, 1, 23, 23, 4.5], glyph: wall({ lx: 5, ly0: 7.5, ly1: 16.5, rx: 19, ry0: 4, ry1: 20, flat: [[7, 17, 9, 11], [9, 15, 13, 15]], r: 0 }) },
      20: { plate: [1, 1, 19, 19, 4], glyph: wall({ lx: 4, ly0: 6.5, ly1: 13.5, rx: 16, ry0: 3.5, ry1: 16.5, flat: [[6, 14, 9, 11]], r: 0 }) },
      16: { plate: [1, 1, 15, 15, 3], glyph: wall({ lx: 3, ly0: 5.5, ly1: 10.5, rx: 13, ry0: 3, ry1: 13, flat: [[5, 11, 7, 9]], r: 0 }) },
    }[s]),
    colors: {
      // myGKBJ's own golds: #e0c362 (light end) and #a58127 (bronze end); night plate is warm black
      gold: '#e0c362', bronze: '#a58127', grad: ['#a58127', '#e9cf74'], plate: ['#2a251c', '#0f0d0a'],
      dark: { mark: 'url(#g)', word: '#f3ede1' }, light: { mark: '#a58127', word: '#1c1811' },
    },
    lockup: { markH: 1.55, gapH: 0.34, stackMarkH: 2.5, stackGap: 0.5, optical: -1 },
    ui: { 16: wall({ lx: 0.5, ly0: 3.5, ly1: 12.5, rx: 15.5, ry0: 0.5, ry1: 15.5, flat: [[3, 12, 5, 7], [5, 10, 9, 11]], r: 0 }),
          20: wall({ lx: 1, ly0: 4.5, ly1: 15.5, rx: 19, ry0: 1, ry1: 19, flat: [[4, 15, 7, 9], [6, 13, 11, 13]], r: 0 }) },
  },
};

// ---------- SVG writers ----------
export const HINTED = [16, 20, 24, 30, 32, 36];
const svg = (vb, body, w, h) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${vb}"${w ? ` width="${w}" height="${h}"` : ''}>${body}</svg>\n`;
function defs(key, kind) {
  const c = D[key].colors;
  if (key === 'b-banner') return `<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${c.grad[0]}"/><stop offset="1" stop-color="${c.grad[1]}"/></linearGradient></defs>`;
  if (key === 'c-wall' && kind !== 'light') return `<defs><linearGradient id="g" x1="0" y1="0.3" x2="1" y2="0.7"><stop offset="0" stop-color="${c.grad[0]}"/><stop offset="1" stop-color="${c.grad[1]}"/></linearGradient></defs>`;
  return '';
}
function plateDefs(colors) {
  // 120 degree monochrome gradient, lighter at the top left (Microsoft's app icon guidance)
  return `<linearGradient id="p" x1="0.07" y1="0" x2="0.93" y2="1"><stop offset="0" stop-color="${colors[0]}"/><stop offset="1" stop-color="${colors[1]}"/></linearGradient>`;
}
export function iconSvg(key, size) {
  const d = D[key], s = HINTED.includes(size) ? size : 48, spec = d.icon(s), c = d.colors;
  const plate = spec.plate ? `<path d="${rect(spec.plate[0], spec.plate[1], spec.plate[2], spec.plate[3], spec.plate[4])}" fill="url(#p)"/>` : '';
  // a hairline inner edge keeps a dark plate visible on a dark taskbar
  const rim = spec.plate ? `<path d="${rect(spec.plate[0] + 0.5 * s / 48, spec.plate[1] + 0.5 * s / 48, spec.plate[2] - 0.5 * s / 48, spec.plate[3] - 0.5 * s / 48, spec.plate[4] - 0.5 * s / 48)}" fill="none" stroke="#ffffff" stroke-opacity="${s <= 24 ? 0.14 : 0.08}" stroke-width="${f(s / 48)}"/>` : '';
  let fill = c.glyph ?? 'url(#g)';
  let gdefs = '';
  if (key === 'b-banner') gdefs = `<linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${c.grad[0]}"/><stop offset="1" stop-color="${c.grad[1]}"/></linearGradient>`;
  if (key === 'c-wall') gdefs = `<linearGradient id="g" x1="0" y1="0.3" x2="1" y2="0.7"><stop offset="0" stop-color="${c.grad[0]}"/><stop offset="1" stop-color="${c.grad[1]}"/></linearGradient>`;
  const pd = spec.plate ? plateDefs(c.plate ?? ['#3a3a3a', '#141414']) : '';
  return svg(`0 0 ${s} ${s}`, `<defs>${pd}${gdefs}</defs>${plate}${rim}<path d="${spec.glyph}" fill="${fill}" fill-rule="evenodd"/>`, s, s);
}
function markSvg(key, kind) {
  const d = D[key], [x0, y0, x1, y1] = d.markBox, pad = 2;
  const fill = kind === 'mono' ? 'currentColor' : d.colors[kind].mark;
  return svg(`${x0 - pad} ${y0 - pad} ${x1 - x0 + 2 * pad} ${y1 - y0 + 2 * pad}`, `${kind === 'mono' ? '' : defs(key, kind)}<path d="${d.mark}" fill="${fill}" fill-rule="evenodd"/>`);
}
const read = (p) => readFileSync(ROOT + p, 'utf8');
function wordmark(key) { return JSON.parse(read(`directions/${key}/wordmark.json`)); }
function wordSvg(key, kind) {
  const w = wordmark(key), pad = 20;
  return svg(`${f(w.xMin - pad)} ${f(w.yMin - pad)} ${f(w.xMax - w.xMin + 2 * pad)} ${f(w.yMax - w.yMin + 2 * pad)}`, `<path d="${w.d}" fill="${D[key].colors[kind].word}"/>`);
}
/** Lockups in font units: the mark is scaled to a multiple of the cap height. */
export function lockup(key, kind, layout) {
  const d = D[key], w = wordmark(key), L = d.lockup, cap = w.capHeight;
  const [mx0, my0, mx1, my1] = d.markBox, mw = mx1 - mx0, mh = my1 - my0;
  const fillM = kind === 'mono' ? 'currentColor' : d.colors[kind].mark, fillW = kind === 'mono' ? 'currentColor' : d.colors[kind].word;
  const pre = kind === 'mono' ? '' : defs(key, kind);
  if (layout === 'h') {
    const k = (L.markH * cap) / mh, gap = L.gapH * cap * 2.2;
    const ty = -cap / 2 - (mh * k) / 2;                         // mark centred on the cap height
    const wx = mw * k + gap - w.xMin;
    const x1 = wx + w.xMax, yTop = Math.min(ty, w.yMin), yBot = Math.max(ty + mh * k, w.yMax), pad = cap * 0.1;
    return svg(`${f(-pad)} ${f(yTop - pad)} ${f(x1 + 2 * pad)} ${f(yBot - yTop + 2 * pad)}`,
      `${pre}<g transform="translate(0 ${f(ty)}) scale(${f(k)}) translate(${-mx0} ${-my0})"><path d="${d.mark}" fill="${fillM}" fill-rule="evenodd"/></g><g transform="translate(${f(wx)} 0)"><path d="${w.d}" fill="${fillW}"/></g>`);
  }
  const k = (L.stackMarkH * cap) / mh, ww = w.xMax - w.xMin, W = Math.max(ww, mw * k);
  // `optical`: grid units to move the mark so its visual centre (between box centre and centroid) sits over the word
  const mxT = (W - mw * k) / 2 + (L.optical ?? 0) * k, myT = 0, by = mh * k + L.stackGap * cap + cap, pad = cap * 0.1;
  return svg(`${f(-pad)} ${f(-pad)} ${f(W + 2 * pad)} ${f(by + w.yMax + 2 * pad)}`,
    `${pre}<g transform="translate(${f(mxT)} ${myT}) scale(${f(k)}) translate(${-mx0} ${-my0})"><path d="${d.mark}" fill="${fillM}" fill-rule="evenodd"/></g><g transform="translate(${f((W - ww) / 2 - w.xMin)} ${f(by)})"><path d="${w.d}" fill="${fillW}"/></g>`);
}

// The owner chose A, Cue, on 2026-12-11: its files are also written to final/, the set the app uses.
export const CHOSEN = 'a-cue';

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  for (const key of Object.keys(D)) {
    for (const dir of key === CHOSEN ? [`${ROOT}directions/${key}/`, `${ROOT}final/`] : [`${ROOT}directions/${key}/`]) writeAll(key, dir);
  }
}

function writeAll(key, dir) {
  mkdirSync(dir, { recursive: true });
  const out = (name, s) => writeFileSync(dir + name, s);
  for (const kind of ['dark', 'light', 'mono']) {
    out(`mark-${kind}.svg`, markSvg(key, kind));
    out(`lockup-horizontal-${kind}.svg`, lockup(key, kind, 'h'));
    out(`lockup-stacked-${kind}.svg`, lockup(key, kind, 'v'));
  }
  out('wordmark-dark.svg', wordSvg(key, 'dark')); out('wordmark-light.svg', wordSvg(key, 'light'));
  if (!dir.endsWith(`${key}/`)) out('wordmark.json', read(`directions/${key}/wordmark.json`));
  out('icon.svg', iconSvg(key, 48));
  for (const s of HINTED) out(`icon-${s}.svg`, iconSvg(key, s));
  for (const s of [16, 20]) out(`mark-ui-${s}.svg`, svg(`0 0 ${s} ${s}`, `<path d="${D[key].ui[s]}" fill="currentColor" fill-rule="evenodd"/>`, s, s));
  console.log('wrote', dir);
}
export { D };
