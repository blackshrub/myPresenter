#!/usr/bin/env node
// Reads prototype/tokens.css and measures every text/background and non-text pair the design
// system specifies, for each direction: WCAG 2.2 contrast ratio and APCA Lc (|Lc| shown), plus
// colour-vision-deficiency distances between the semantic colours.
// Usage: node docs/ui/tools/check-tokens.mjs [--md]     Exit 1 if direction A misses a target.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { parseHex, over, wcagRatio, apcaLc, simulate, deltaE, CVD_KINDS } from './colormath.mjs';

const css = readFileSync(fileURLToPath(new URL('../prototype/tokens.css', import.meta.url)), 'utf8');
function block(selector) {
  const i = css.indexOf(selector + ' {');
  if (i < 0) return {};
  const body = css.slice(i, css.indexOf('}', i));
  const vars = {};
  for (const m of body.matchAll(/--([a-z0-9-]+):\s*([^;]+);/g)) vars[m[1]] = m[2].trim();
  return vars;
}
const shared = block(':root');
const dirs = { a: 'A own system', b: 'B Fluent 2', c: 'C Material 3' };

function colour(v, name, bg) {
  const s = v[name];
  if (!s) throw new Error(`missing --${name}`);
  const rgba = /rgba\(([^)]+)\)/.exec(s);
  if (rgba) { const [r, g, b, a] = rgba[1].split(',').map(Number); return over([r, g, b, a], bg); }
  return parseHex(s.split(/\s/)[0]);
}

// [foreground, background, role]; a background "x+y" means token x composited over y.
const TEXT = [
  ...['text-1', 'text-2', 'text-3'].flatMap((t) =>
    ['bg-mat', 'bg-base', 'bg-panel', 'bg-raised', 'bg-control', 'bg-control-hover'].map((b) => [t, b, t])),
  // A selected control's label is text-1 on the selection grey (layout v2); text-2 never sits there.
  ['text-1', 'select', 'text-1-select'],
  // Disabled text never sits on a hover fill or a selection tint: disabled items take neither.
  ...['bg-mat', 'bg-base', 'bg-panel', 'bg-raised', 'bg-control'].map((b) => ['text-4', b, 'text-4']),
  ['on-accent', 'accent', 'on-fill'], ['on-live', 'live', 'on-fill'], ['on-next', 'next', 'on-fill'], ['on-warn', 'warn', 'on-fill'],
];
const NONTEXT = [
  ...['live', 'next', 'accent', 'warn', 'err', 'ok', 'stroke-strong', 'select-stroke', 'focus-outer'].flatMap((f) =>
    ['bg-mat', 'bg-panel', 'bg-raised'].map((b) => [f, b, 'non-text'])),
  
];
// Direction A only: the output level meter (fill against its track and against the pane). The hot
// segment never touches the normal fill: a 2 px gap in the track colour separates them, so its
// neighbour is the track (meter-hot / meter is 1.33:1 and must stay apart).
const NONTEXT_A = [['meter', 'meter-track', 'non-text'], ['meter-hot', 'meter-track', 'non-text'], ['meter', 'bg-panel', 'non-text']];
// Targets: WCAG ratio and |APCA Lc|. text-1 must carry body text; text-2 small secondary labels;
// text-3 is only for non-essential hints; text-4 is disabled (WCAG exempts it, APCA floor 30).
const TARGET = {
  'text-1': { wcag: 7, lc: 90 }, 'text-2': { wcag: 7, lc: 75 }, 'text-3': { wcag: 4.5, lc: 45 },
  'text-4': { wcag: 0, lc: 30 }, 'on-fill': { wcag: 4.5, lc: 60 }, 'non-text': { wcag: 3, lc: 15 },
};
// text-1 on hover fills and selection tint is allowed to dip slightly: never body text there.
const RELAX = { 'text-1': 88 };
// The selected surface carries short labels.
TARGET['text-1-select'] = { ...TARGET['text-1'], lc: 87.5 };

const md = process.argv.includes('--md');
let failA = 0;
const out = [];
for (const [key, label] of Object.entries(dirs)) {
  // B and C never had layout v2's region stroke and selection grey: they borrow A's.
  const v = { ...shared, ...block(':root[data-dir="a"]'), ...block(`:root[data-dir="${key}"]`) };
  const bgOf = (b) => {
    if (b.includes('+')) { const [x, y] = b.split('+'); return colour(v, x, colour(v, y)); }
    return colour(v, b);
  };
  out.push(`\n### ${label}\n`);
  out.push('| Foreground | Background | WCAG | APCA Lc | Target | Result |');
  out.push('| --- | --- | ---: | ---: | --- | --- |');
  for (const [f, b, role] of [...TEXT, ...NONTEXT, ...(key === 'a' ? NONTEXT_A : [])]) {
    const bg = bgOf(b), fg = colour(v, f, bg);
    const w = wcagRatio(fg, bg), lc = Math.abs(apcaLc(fg, bg));
    const t = TARGET[role];
    const lcMin = (b.startsWith('bg-control') || b.includes('accent-tint')) && RELAX[role] ? RELAX[role] : t.lc;
    const ok = w >= t.wcag && lc >= lcMin;
    if (!ok && key === 'a') failA++;
    out.push(`| ${f} | ${b} | ${w.toFixed(2)} | ${lc.toFixed(1)} | ${t.wcag ? t.wcag + ':1, ' : ''}Lc ${lcMin} | ${ok ? 'pass' : '**miss**'} |`);
  }
  if (key === 'a') {
    const sem = ['live', 'next', 'accent', 'warn', 'err', 'ok'];
    out.push('\nColour-vision check, OKLab distance between semantic colours (above ~0.10 reads as different at a glance; below needs shape or text):\n');
    out.push('| Pair | Normal | Protan | Deutan | Tritan |');
    out.push('| --- | ---: | ---: | ---: | ---: |');
    for (let i = 0; i < sem.length; i++) for (let j = i + 1; j < sem.length; j++) {
      const a = colour(v, sem[i]), b = colour(v, sem[j]);
      const cells = ['none', ...CVD_KINDS].map((k) => (k === 'none' ? deltaE(a, b) : deltaE(simulate(a, k), simulate(b, k))).toFixed(3));
      out.push(`| ${sem[i]} / ${sem[j]} | ${cells.join(' | ')} |`);
    }
  }
}
const text = out.join('\n');
console.log(md ? text : text.replace(/\*\*/g, ''));
console.log(`\nDirection A misses: ${failA}`);
process.exit(failA ? 1 : 0);
