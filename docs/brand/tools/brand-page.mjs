#!/usr/bin/env node
// Writes docs/brand/showcase/index.html: one self-contained page (no network, no web fonts) that
// presents the three directions from their SVG masters and the real PNG exports (inlined).
// Run after marks.mjs and export.mjs:  node docs/brand/tools/brand-page.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { D, rounded, CHOSEN } from './marks.mjs';
import { parseHex, wcagRatio, apcaLc, oklch, deltaE, simulate, CVD_KINDS } from '../../ui/tools/colormath.mjs';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const KEYS = ['a-cue', 'b-banner', 'c-wall'];
const read = (p) => readFileSync(ROOT + p, 'utf8');
const wm = (k) => JSON.parse(read(`directions/${k}/wordmark.json`));
const png = (k, s) => `data:image/png;base64,${readFileSync(`${ROOT}exports/${k}/icon-${s}.png`).toString('base64')}`;
const parts = (d) => d.split(/(?<=Z)/);
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
let uid = 0;
/** Inline an SVG file, giving its ids a page-unique suffix (inline SVGs share one id space). */
function inline(svgText, attrs = '') {
  const n = ++uid;
  return svgText.trim().replace(/id="([^"]+)"/g, `id="$1-${n}"`).replace(/url\(#([^)]+)\)/g, `url(#$1-${n})`)
    .replace('<svg ', `<svg ${attrs} `);
}
const file = (k, name, attrs = '') => inline(read(`directions/${k}/${name}`), attrs);

// ---------- copy (owner-facing; checked with no-ai-writing-signs/check.mjs) ----------
const COPY = {
  'a-cue': {
    title: 'Cue',
    idea: 'A play triangle cut into three lines of text. The operator’s job is to send the next line at the right moment, and the mark is lines of words already moving.',
    built: 'Triangle 33 × 36 units on the 48 grid, apexes (10, 6), (43, 24), (10, 42). Three bands of 10 with gaps of 3. Outer corners 2 units (Microsoft’s 2 px at 48), cut corners 0.8. Its box sits 2.5 units right of centre, because a triangle’s weight sits toward its flat side.',
    type: 'Host Grotesk at weight 640 (Element Type, 2023; SIL Open Font License 1.1). Spaced so every pair encloses the same white area in the x-height, then outlined.',
    colour: 'No brand hue. Near-white on graphite, the same neutral world as the console. The icon sits on a graphite plate so it holds on light and dark taskbars.',
    motion: 'Splash, 1.34 s of motion: the top and bottom lines wipe in, the middle line arrives last with its point, then the mark pulls back and goes (anticipation and follow-through), and the name wipes in behind it. In the app it plays in the empty slides pane only while the app waits for the core at start, after 300 ms, and leaves on the frame the core answers. Title bar, 0.52 s: the three lines step forward one after another and settle, once, when the console is ready.',
    flutter: 'CustomPainter with the three band paths (path_parsing, already a dependency of the UI). One AnimationController; each band clips with canvas.clipRect driven by an Interval with the ease-out curve; the cue is a TweenSequence on a translate.',
    downsides: ['At 16 px it reads as a play button before it reads as lines; iA Presenter also uses play.', 'It says presentation software and nothing about a church.', 'Monochrome is calm in the console and easy to overlook in a colourful taskbar.'],
  },
  'b-banner': {
    title: 'Banner',
    idea: 'A capital P drawn as a screen raised on its pole, its counter a line of words. Putting the words up where the whole room can see them is the operator’s work; Isaiah 11:12 raises a banner so the people gather, and Exodus 17:15 names the Lord “my banner” (TB: TUHANlah panji-panjiku).',
    built: 'Pole 8 × 37 units, panel 30 × 24, both from (10, 6) on the 48 grid. The counter is a slot 15 × 4 at the panel’s middle, square where it meets the pole and round at its end, like a line of text. Screen corners 6 units, outer corners 2, inner corner 1 (Microsoft’s interior radius).',
    type: 'Plus Jakarta Sans at weight 720 by Tokotype, a type foundry in Jakarta (SIL Open Font License 1.1), spaced by measured white area and outlined.',
    colour: 'Banner violet #8f54dc, oklch(0.58 0.20 300), with a 120° gradient from #a05ae1 to #8747d7. Violet is the colour of Advent and Lent. Both ends of the gradient pass 3:1 on the light and the dark Windows taskbar, so the icon needs no plate: it is the P itself.',
    motion: 'Splash, 1.7 s of motion in a 2.5 s hold: the pole rises, the panel unfurls from it with a 3 % overshoot that settles (follow-through), the line is cut into it, and the letters of the name rise one by one 28 ms apart. Title bar, 0.48 s: the line is erased and written again, as when the next slide goes out.',
    flutter: 'CustomPainter: pole and panel as paths, the panel scaled from the pole’s edge, the counter cut with Path.combine(PathOperation.difference) at an animated length; eleven glyph paths with staggered Intervals.',
    downsides: ['It is a letter. Microsoft’s guidance prefers a picture to a letter, and P is also PowerPoint’s letter.', 'Seen quickly, a panel on a pole can read as a flag.', 'Violet is popular in software at the moment; Material’s default seed colour is a violet.'],
  },
  'c-wall': {
    title: 'Wall',
    idea: 'The screen wall seen from the seats, turned toward the room, with two lines of a song on it. The gold comes from myGKBJ and from the church’s own name (Kencana means golden), so the two apps read as one family.',
    built: 'A wall in one-point perspective: near edge 38 units tall, far edge 26, 38 units deep. The lines are drawn in wall space and projected with the same homography, so they shrink toward the far edge. From 16 to 24 px they are redrawn level on whole pixels. Corners 1.5 units.',
    type: 'Literata (TypeTogether for Google; SIL Open Font License 1.1), a book face made for long reading. “my” in the italic at 460, echoing the script “My” of myGKBJ; “Presenter” upright at 620.',
    colour: 'myGKBJ’s own golds, #e0c362 and #a58127, on warm black. Measured: the light gold sits 0.041 from the console’s amber warning and the bronze 0.035 from the LIVE red for deuteranopes, so gold stays in the icon, splash, installer and documents and never enters the console.',
    motion: 'Splash, 1.6 s of motion in a 2.6 s hold: light enters the wall at its far edge and sweeps to its near edge while the wall turns the last few degrees toward you, the two lines dissolve in, then “my” and “Presenter” rise in turn. Title bar, 0.7 s: the lines dissolve into the next pair, the transition the church uses most.',
    flutter: 'CustomPainter: the wall path with a LinearGradient shader whose stops follow the sweep, the lines drawn with animated alpha, two Transform + Opacity layers for the word runs.',
    downsides: ['Perspective breaks Microsoft’s straight-on rule; the guidance allows it when the picture needs depth, but it is still an exception.', 'At 16 px it is a gold shape with one bar, the weakest of the three at the smallest size.', 'Gold with a serif leans formal, nearer a wedding invitation than a tool.'],
  },
};

// ---------- measured colour ----------
const BGS = [['bg-base', '#121212'], ['bg-panel', '#181818'], ['white', '#ffffff'], ['taskbar dark', '#202020'], ['taskbar light', '#f3f3f3']];
const SEM = { 'LIVE red': '#d93036', 'NEXT green': '#3fd2a4', 'warning amber': '#f2b540', 'selection blue': '#78b0ff' };
const SWATCHES = {
  'a-cue': [['Mark on dark', '#f2f2f2'], ['Mark on light', '#141414'], ['Plate', '#2a2a2a']],
  'b-banner': [['Banner violet', '#8f54dc'], ['Gradient light', '#a05ae1'], ['Gradient dark', '#8747d7']],
  'c-wall': [['Gold', '#e0c362'], ['Bronze', '#a58127'], ['Night', '#16130e']],
};
function measure(hex) {
  const c = parseHex(hex), [L, C, H] = oklch(c);
  const on = BGS.map(([, b]) => wcagRatio(c, parseHex(b)));
  let near = ['', 9];
  for (const [n, s] of Object.entries(SEM)) {
    const dmin = Math.min(deltaE(c, parseHex(s)), ...CVD_KINDS.map((k) => deltaE(simulate(c, k), simulate(parseHex(s), k))));
    if (dmin < near[1]) near = [n, dmin];
  }
  return { L, C, H, on, near };
}

// ---------- splash stages (animated) ----------
function splash(key) {
  const d = D[key], w = wm(key), L = d.lockup, cap = 30, s = cap / w.capHeight;
  const [mx0, my0, mx1, my1] = d.markBox, mh = my1 - my0, mw = mx1 - mx0, k = (L.stackMarkH * cap) / mh;
  const top = 76, mx = (480 - mw * k) / 2 + (L.optical ?? 0) * k, base = top + mh * k + L.stackGap * cap + cap;
  const wx = (480 - (w.xMax - w.xMin) * s) / 2 - w.xMin * s;
  const n = ++uid, markT = `translate(${mx.toFixed(2)} ${top}) scale(${k.toFixed(4)}) translate(${-mx0} ${-my0})`;
  const wordT = `translate(${wx.toFixed(2)} ${base.toFixed(2)}) scale(${s.toFixed(5)})`;
  const glyphs = (cls, from = 0, to = w.glyphs.length) => w.glyphs.slice(from, to).map((g, i) => `<path class="${cls}" style="--i:${i}" d="${g}"/>`).join('');
  let mark = '', word = '', defs = '', bg = '#0c0c0c';
  if (key === 'a-cue') {
    const [t, m, b] = parts(d.mark);
    mark = `<g class="a-go"><g transform="${markT}" fill="#f2f2f2"><path class="a-band a-1" d="${t}"/><path class="a-band a-3" d="${b}"/><path class="a-band a-2" d="${m}"/></g></g>`;
    word = `<g class="a-word"><g transform="${wordT}" fill="#f2f2f2"><path d="${w.d}"/></g></g>`;
  }
  if (key === 'b-banner') {
    const pole = rounded([[10, 6], [18, 6], [18, 43], [10, 43]], [2, 0, 2, 2]), panel = rounded([[10, 6], [40, 6], [40, 30], [10, 30]], [2, 6, 6, 0]);
    defs = `<linearGradient id="bg${n}" gradientUnits="userSpaceOnUse" x1="10" y1="6" x2="40" y2="43"><stop offset="0" stop-color="${D[key].colors.grad[0]}"/><stop offset="1" stop-color="${D[key].colors.grad[1]}"/></linearGradient>
      <mask id="bm${n}" maskUnits="userSpaceOnUse" x="0" y="0" width="48" height="48"><rect width="48" height="48" fill="#fff"/><path class="b-slot" d="${parts(d.mark)[1]}" fill="#000"/></mask>`;
    mark = `<g transform="${markT}"><g mask="url(#bm${n})" fill="url(#bg${n})"><path class="b-pole" d="${pole}"/><path class="b-panel" d="${panel}"/></g></g>`;
    word = `<g transform="${wordT}" fill="#f2f2f2">${glyphs('b-g')}</g>`;
  }
  if (key === 'c-wall') {
    bg = '#0b0a08';
    const [wall, l1, l2] = parts(d.mark);
    defs = `<linearGradient id="cg${n}" x1="0" y1="0.3" x2="1" y2="0.7"><stop offset="0" stop-color="#a58127"/><stop offset="1" stop-color="#e9cf74"/></linearGradient>
      <linearGradient id="cs${n}" x1="0" x2="1"><stop offset="0.5" stop-color="#fff"/><stop offset="0.6" stop-color="#000"/></linearGradient>
      <mask id="cm${n}" maskUnits="userSpaceOnUse" x="-60" y="0" width="160" height="48"><rect class="c-sweep" x="0" y="0" width="96" height="48" fill="url(#cs${n})"/><path class="c-line c-l1" d="${l1}" fill="#000"/><path class="c-line c-l2" d="${l2}" fill="#000"/></mask>`;
    mark = `<g transform="${markT}"><g class="c-turn"><path d="${wall}" fill="url(#cg${n})" mask="url(#cm${n})"/></g></g>`;
    word = `<g transform="${wordT}" fill="#f3ede1"><g class="c-run c-r1">${glyphs('', 0, 2)}</g><g class="c-run c-r2">${glyphs('', 2)}</g></g>`;
  }
  return `<svg class="splash ${key}" viewBox="0 0 480 300" role="img" aria-label="${COPY[key].title}: logo animation"><defs>${defs}</defs><rect width="480" height="300" fill="${bg}"/>${mark}${word}</svg>`;
}

// ---------- console title bar (1:1, design tokens of direction A) ----------
function microMark(key, size) {
  const d = D[key], n = ++uid, p = parts(d.ui[size]);
  let body = '';
  if (key === 'a-cue') body = `<path class="m-a m-1" d="${p[0]}"/><path class="m-a m-3" d="${p[2]}"/><path class="m-a m-2" d="${p[1]}"/>`;
  if (key === 'b-banner') body = `<mask id="mm${n}" maskUnits="userSpaceOnUse" x="0" y="0" width="${size}" height="${size}"><rect width="${size}" height="${size}" fill="#fff"/><path class="m-b" d="${p[1]}" fill="#000"/></mask><path d="${p[0]}" mask="url(#mm${n})"/>`;
  if (key === 'c-wall') {
    const alt = size === 16 ? [[4, 11, 5, 7], [3, 12, 9, 11]] : [[5, 14, 7, 9], [4, 15, 11, 13]];
    const r = ([x0, x1, y0, y1]) => `M${x0} ${y0}H${x1}V${y1}H${x0}Z`;
    body = `<mask id="mm${n}" maskUnits="userSpaceOnUse" x="0" y="0" width="${size}" height="${size}"><rect width="${size}" height="${size}" fill="#fff"/><path class="m-cn" d="${p[1]}${p[2]}" fill="#000"/><path class="m-co" d="${alt.map(r).join('')}" fill="#000"/></mask><path d="${p[0]}" mask="url(#mm${n})"/>`;
  }
  return `<svg class="micro ${key}" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" fill="currentColor" aria-hidden="true">${body}</svg>`;
}
function wordInline(key, px) {
  const w = wm(key), s = px / 1000, h = (w.yMax - w.yMin) * s;
  const down = ((w.yMax + w.yMin) / 2 + w.capHeight / 2) * s;   // moves the cap-height centre onto the row centre
  return `<svg class="tb-word" viewBox="${w.xMin} ${w.yMin} ${w.xMax - w.xMin} ${w.yMax - w.yMin}" width="${((w.xMax - w.xMin) * s).toFixed(1)}" height="${h.toFixed(1)}" style="position:relative;top:${down.toFixed(1)}px" role="img" aria-label="myPresenter" fill="currentColor"><path d="${w.d}"/></svg>`;
}
function titlebar(key, size = 16, { caption = true } = {}) {
  const cap = caption ? `<div class="caption"><img src="${png(key, 16)}" width="16" height="16" alt=""><span>myPresenter</span><i></i><b class="cb">&#x2012;</b><b class="cb">&#x25a1;</b><b class="cb">&#x2715;</b></div>` : '';
  return `<div class="console">${cap}<div class="appbar"><span class="brand" data-micro>${microMark(key, size)}${wordInline(key, 14)}</span>
    <span class="tab on">Show <kbd>Ctrl+1</kbd></span><span class="tab">Plan <kbd>Ctrl+2</kbd></span><span class="tab">Edit <kbd>Ctrl+3</kbd></span><span class="tab">Screens <kbd>Ctrl+4</kbd></span>
    <span class="grow"></span><span class="search">Search <kbd>Ctrl+K</kbd></span><span class="grow"></span><span class="clock">09.41.27</span></div></div>`;
}

// ---------- Windows 11 taskbar, 100 % scale: 48 px bar, 24 px icons on 40 px tiles ----------
function taskbar(key, theme) {
  const others = theme === 'dark' ? ['#5b6470', '#3e7a5f', '#7a5b3e', '#5d5d5d'] : ['#9aa3ae', '#6ba58a', '#b58e63', '#9b9b9b'];
  const ph = (c, i) => `<span class="tile"><svg width="24" height="24" viewBox="0 0 24 24"><rect x="${i % 2 ? 3 : 2}" y="${i % 2 ? 3 : 2}" width="${i % 2 ? 18 : 20}" height="${i % 2 ? 18 : 20}" rx="${i % 2 ? 9 : 5}" fill="${c}"/></svg></span>`;
  return `<div class="taskbar ${theme}" role="img" aria-label="${COPY[key].title} icon on a ${theme} Windows 11 taskbar">${others.slice(0, 2).map(ph).join('')}<span class="tile run"><img src="${png(key, 24)}" width="24" height="24" alt=""></span>${others.slice(2).map((c, i) => ph(c, i + 2)).join('')}</div>`;
}

// ---------- the 48 grid construction drawing ----------
function construction(key) {
  const d = D[key];
  const lines = Array.from({ length: 49 }, (_, i) => `<path d="M${i} 0V48M0 ${i}H48" stroke="${i % 4 ? '#222' : '#333'}" stroke-width="${i % 4 ? 0.06 : 0.1}"/>`).join('');
  const fill = key === 'b-banner' ? '#8747d7' : key === 'c-wall' ? '#c9a548' : '#ededed';
  const [x0, y0, x1, y1] = d.markBox;
  const guide = `<rect x="${x0}" y="${y0}" width="${x1 - x0}" height="${y1 - y0}" fill="none" stroke="#78b0ff" stroke-opacity=".5" stroke-width=".1" stroke-dasharray=".4 .4"/>`;
  return `<svg class="grid48" viewBox="-2 -2 52 52" role="img" aria-label="${COPY[key].title} on the 48 unit grid">${lines}<rect x="0" y="0" width="48" height="48" fill="none" stroke="#3a3a3a" stroke-width=".1"/>${guide}<path d="${d.mark}" fill="${fill}" fill-opacity=".92" fill-rule="evenodd"/>
    <text x="0" y="-0.6" font-size="1.4" fill="#7f7f7f">0</text><text x="46.2" y="-0.6" font-size="1.4" fill="#7f7f7f">48</text></svg>`;
}

// ---------- ruled out on the way (sketch geometry) ----------
const RULED = [
  ['Cross in a slab', 'At 16 px it reads as a Bible cover or a tombstone, and the church seal already carries the cross.', '<path d="M8 6h32a4 4 0 0 1 4 4v28a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4V10a4 4 0 0 1 4-4z M22.5 12v6h-7v3.5h7V36h3V21.5h7V18h-7v-6z" fill-rule="evenodd"/>'],
  ['Stacked lines', 'Reads as the align-left button in every text editor.', [12, 22, 32, 22, 12].map((l, i) => `<rect x="8" y="${8 + i * 7}" width="${l}" height="4" rx="2"/>`).join('')],
  ['Lamp on a stand', 'A disc on a bar is the info glyph, and Patreon’s mark is a circle beside a bar.', '<circle cx="27" cy="18" r="11"/><rect x="10" y="7" width="6" height="35" rx="1"/>'],
  ['Dissolve', 'Two overlapping slides become the copy icon at small sizes.', '<rect x="4" y="8" width="28" height="20" rx="4" opacity=".55"/><rect x="16" y="20" width="28" height="20" rx="4" opacity=".55"/>'],
  ['Screen and seats', 'A bar over an arc is the person icon.', '<rect x="8" y="6" width="32" height="12" rx="3"/><path d="M6 42a18 12 0 0 1 36 0h-6a12 7 0 0 0-24 0z"/>'],
  ['Play over a line', 'Turned on its side, it is the eject symbol.', '<path d="M8 8 L30 20 L8 32Z"/><rect x="8" y="36" width="32" height="5" rx="2.5"/>'],
];

// ---------- page ----------
function chapter(key, idx) {
  const c = COPY[key], letter = 'ABC'[idx];
  const sw = SWATCHES[key].map(([n, hex]) => {
    const m = measure(hex);
    return `<tr><th><span class="chip" style="background:${hex}"></span>${n}</th><td class="num">${hex}</td><td class="num">${m.L.toFixed(2)} ${m.C.toFixed(2)} ${m.H.toFixed(0)}</td>${m.on.map((v) => `<td class="num${v < 3 ? ' low' : ''}">${v.toFixed(2)}</td>`).join('')}<td class="num">${m.near[0]} ${m.near[1].toFixed(3)}</td></tr>`;
  }).join('');
  const sizes = [16, 20, 24, 32, 48].map((s) => `<figure><img src="${png(key, s)}" width="${s}" height="${s}" alt="${s} px"><figcaption>${s}</figcaption></figure>`).join('');
  return `
<section class="chapter" id="${key}" aria-labelledby="${key}-h">
  <header class="ch-head"><span class="letter" aria-hidden="true">${letter}</span><div><h2 id="${key}-h">${c.title}${key === CHOSEN ? '<span class="chosen">Chosen 2026-12-11</span>' : ''}</h2><p class="idea">${c.idea}</p></div></header>
  <div class="hero"><div class="stage big" data-replay>${splash(key)}<button class="replay-one" type="button">Replay</button></div></div>
  <div class="cols">
    <div class="text"><h3>Mark</h3><p>${c.built}</p></div>
    <div class="spec">${construction(key)}</div>
  </div>
  <div class="cols">
    <div class="text"><h3>Wordmark and lockups</h3><p>${c.type}</p><p class="small">Clear space around any lockup: one cap height. Smallest size: mark 16 px, horizontal lockup 20 px tall.</p></div>
    <div class="spec lockups">
      <div class="plate dark">${file(key, 'lockup-horizontal-dark.svg', 'class="lk-h"')}</div>
      <div class="plate light">${file(key, 'lockup-horizontal-light.svg', 'class="lk-h"')}</div>
      <div class="plate dark sq">${file(key, 'lockup-stacked-dark.svg', 'class="lk-v"')}</div>
      <div class="plate light sq">${file(key, 'lockup-stacked-light.svg', 'class="lk-v"')}</div>
      <div class="plate dark sq">${file(key, 'mark-dark.svg', 'class="lk-m"')}</div>
      <div class="plate light sq">${file(key, 'mark-light.svg', 'class="lk-m"')}</div>
    </div>
  </div>
  <div class="cols">
    <div class="text"><h3>Colour</h3><p>${c.colour}</p><p class="small">Inside the console the mark is drawn in text-1 (#ededed) in every direction: there, colour means state.</p></div>
    <div class="spec"><table class="measure"><caption>WCAG contrast against each surface, and the smallest OKLab distance to a tally colour (normal vision and the three colour-blind simulations)</caption>
      <thead><tr><th>Colour</th><th>Hex</th><th>OKLCH</th>${BGS.map(([n, h]) => `<th>${n}<span>${h}</span></th>`).join('')}<th>Nearest tally colour</th></tr></thead><tbody>${sw}</tbody></table></div>
  </div>
  <div class="cols">
    <div class="text"><h3>App icon</h3><p class="small">Real exports from tools/export.mjs. 16, 20, 24, 30, 32 and 36 px are drawn on their own pixel grid; the rest are the 48 master scaled. The .ico holds all fourteen sizes Windows asks for.</p></div>
    <div class="spec icons">
      <div class="big256"><img src="${png(key, 256)}" width="256" height="256" alt="${c.title} app icon, 256 px"></div>
      <div class="sizes">${sizes}</div>
      <div class="zoom"><img src="${png(key, 16)}" width="128" height="128" alt="16 px icon at 8 times"><img src="${png(key, 24)}" width="192" height="192" alt="24 px icon at 8 times"><p class="small">16 and 24 px at 8×, pixels as Windows gets them.</p></div>
      ${taskbar(key, 'dark')}${taskbar(key, 'light')}
    </div>
  </div>
  <div class="cols wide">
    <div class="text"><h3>In the console</h3><p class="small">Title bar at 1:1 in the console’s own colours: the native caption with the 16 px icon, then the app bar with the mark at 16 px and the wordmark at 14 px. Click the mark to play the title-bar motion.</p></div>
    <div class="spec">${titlebar(key, 16)}${titlebar(key, 20, { caption: false })}</div>
  </div>
  <div class="cols">
    <div class="text"><h3>Motion</h3><p>${c.motion}</p><p class="small">${c.flutter}</p></div>
    <div class="spec"><h3>Downsides</h3><ul class="down">${c.downsides.map((x) => `<li>${x}</li>`).join('')}</ul></div>
  </div>
</section>`;
}

const RB = (() => {
  const g = D['b-banner'].colors.grad.map(measure);
  return { light: Math.min(...g.map((m) => m.on[4])).toFixed(2), dark: Math.min(...g.map((m) => m.on[3])).toFixed(2), near: Math.min(...[...g, measure(D['b-banner'].colors.violet)].map((m) => m.near[1])).toFixed(2) };
})();
const compareRow = (label, cells) => `<div class="rl">${label}</div>${cells.map((h) => `<div class="cell">${h}</div>`).join('')}`;
const page = `<!doctype html>
<html lang="en" data-motion="auto">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>myPresenter brand: three directions</title>
<meta name="description" content="Three brand directions for myPresenter, the presentation app of GKBJ Taman Kencana: marks, wordmarks, app icons at real sizes, the console title bar and the logo animations.">
<link rel="icon" href="${png('b-banner', 32)}">
<style>
:root{--bg:#0c0c0c;--s1:#121212;--s2:#181818;--s3:#1f1f1f;--line:#262626;--stroke:#333;--t1:#ededed;--t2:#d6d6d6;--t3:#a6a6a6;--t4:#7f7f7f;--accent:#78b0ff;
  --font:"Segoe UI Variable Text","Segoe UI",system-ui,-apple-system,"Noto Sans",sans-serif;--display:"Segoe UI Variable Display","Segoe UI",system-ui,sans-serif;
  /* motion tokens */--out:cubic-bezier(.32,.72,0,1);--in:cubic-bezier(.55,0,1,.45);--move:cubic-bezier(.77,0,.175,1);--settle:cubic-bezier(.34,1.22,.64,1)}
*{box-sizing:border-box}html{background:var(--bg);color:var(--t1);font:15px/24px var(--font);-webkit-font-smoothing:antialiased;text-rendering:optimizeLegibility}
body{margin:0}a{color:var(--accent)}h1,h2,h3{font-family:var(--display);font-weight:600;margin:0}
.wrap{max-width:1280px;margin:0 auto;padding:0 40px}
.bar{position:sticky;top:0;z-index:5;background:rgba(12,12,12,.92);backdrop-filter:blur(8px);border-bottom:1px solid var(--line)}
.bar .wrap{display:flex;align-items:center;gap:24px;height:52px}
.bar nav{display:flex;gap:4px}.bar nav a{color:var(--t2);text-decoration:none;padding:6px 10px;border-radius:4px}.bar nav a:hover{background:var(--s3);color:var(--t1)}
.bar .sp{flex:1}
button{font:inherit;color:var(--t1);background:#282828;border:1px solid var(--stroke);border-radius:4px;height:32px;padding:0 12px;cursor:pointer;transition:background-color 83ms linear}
button:hover{background:#313131}button:active{background:#3b3b3b}
button:focus-visible,a:focus-visible,.stage:focus-visible{outline:2px solid #fff;outline-offset:1px;box-shadow:0 0 0 1px #000}
.switch{display:flex;align-items:center;gap:8px;color:var(--t2)}.switch button{width:40px;padding:0;position:relative;border-radius:10px;height:20px;border-color:#757575;background:transparent}
.switch button::after{content:"";position:absolute;left:3px;top:3px;width:12px;height:12px;border-radius:6px;background:var(--t2);transition:transform 150ms var(--out)}
.switch button[aria-pressed=true]{background:var(--accent);border-color:var(--accent)}.switch button[aria-pressed=true]::after{transform:translateX(20px);background:#000}
.intro{padding:96px 0 56px;display:grid;grid-template-columns:minmax(0,7fr) minmax(0,5fr);gap:48px;align-items:end}.intro h1{font-size:56px;line-height:60px;letter-spacing:-.022em;max-width:20ch;text-wrap:balance}
.cover{display:flex;gap:20px;justify-content:flex-end;margin:0}.cover figure{margin:0;display:flex;flex-direction:column;align-items:center;gap:10px}.cover figcaption{font-size:13px;color:var(--t3)}
.intro p{color:var(--t2);max-width:62ch;margin:24px 0 0;font-size:17px;line-height:28px}
.compare{display:grid;grid-template-columns:120px repeat(3,minmax(0,1fr));gap:0 24px;padding:24px 0 96px}
.compare .rl{color:var(--t3);font-size:13px;padding-top:14px;border-top:1px solid var(--line)}
.compare .cell{border-top:1px solid var(--line);padding:12px 0 20px;min-width:0}
.compare .head{border-top:0;padding:0 0 16px}.compare h2{font-size:24px;line-height:32px}.compare .head p{color:var(--t2);margin:6px 0 0;font-size:14px;line-height:22px}
.compare .head a{text-decoration:none;color:inherit}
.stage{position:relative;border-radius:8px;overflow:hidden;cursor:pointer;background:#0c0c0c;outline:1px solid var(--line)}
.stage svg{display:block;width:100%;height:auto}.stage .replay-one{position:absolute;right:12px;bottom:12px;opacity:0;transition:opacity 150ms var(--out)}
.stage:hover .replay-one,.stage:focus-within .replay-one{opacity:1}
.chapter{padding:96px 0;border-top:1px solid var(--line)}
.ch-head{display:grid;grid-template-columns:120px 1fr;gap:24px;align-items:start;margin-bottom:40px}
.letter{font:600 96px/80px var(--display);color:#2c2c2c;letter-spacing:-.04em}
.chosen{display:inline-block;font:600 13px/20px var(--font);color:#000;background:var(--t1);border-radius:3px;padding:0 6px;margin-left:12px;vertical-align:middle}
.ch-head h2{font-size:40px;line-height:48px;letter-spacing:-.01em}.idea{font-size:19px;line-height:30px;color:var(--t2);max-width:60ch;margin:12px 0 0}
.hero{margin:0 0 64px}.stage.big{max-width:960px}
.cols{display:grid;grid-template-columns:minmax(0,4fr) minmax(0,8fr);gap:48px;padding:40px 0;border-top:1px solid var(--line)}
.cols.wide{grid-template-columns:1fr;gap:16px}.cols.wide .text p{max-width:90ch}
.cols h3{font-size:18px;line-height:24px;margin-bottom:10px}.text p{margin:0 0 12px;color:var(--t2);max-width:52ch}.small{font-size:13px;line-height:20px;color:var(--t3)!important}
.grid48{width:100%;max-width:420px;height:auto;background:#101010;border-radius:6px}
.lockups{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.plate{border-radius:6px;display:flex;align-items:center;justify-content:center;padding:36px 24px;min-height:150px}.plate.dark{background:#121212;outline:1px solid var(--line)}.plate.light{background:#fff}
.plate.sq{min-height:220px}.lk-h{height:48px;width:auto;max-width:100%}.lk-v{height:128px;width:auto}.lk-m{height:96px;width:auto}
.lockups .plate:nth-child(5),.lockups .plate:nth-child(6){min-height:180px}
table.measure{border-collapse:collapse;width:100%;font-size:13px;line-height:18px}table.measure caption{text-align:left;color:var(--t3);caption-side:bottom;padding-top:10px}
.measure th,.measure td{text-align:left;padding:8px 10px 8px 0;border-bottom:1px solid var(--line);vertical-align:top;font-weight:400}
.measure thead th{color:var(--t3)}.measure thead th span{display:block;font-variant-numeric:tabular-nums}.measure tbody th{white-space:nowrap}
.num{font-variant-numeric:tabular-nums;white-space:nowrap}.low{color:var(--t4)}
.chip{display:inline-block;width:14px;height:14px;border-radius:3px;vertical-align:-2px;margin-right:8px;outline:1px solid rgba(255,255,255,.14)}
.icons{display:grid;grid-template-columns:auto 1fr;gap:24px 32px;align-items:start}.big256{grid-row:span 2}
.sizes{display:flex;align-items:flex-end;gap:20px;margin:0}.sizes figure{margin:0;display:flex;flex-direction:column;align-items:center;gap:6px}.sizes figcaption{font-size:12px;color:var(--t3)}
.zoom{display:flex;align-items:flex-end;gap:16px;flex-wrap:wrap}.zoom img{image-rendering:pixelated;background:#202020;border-radius:2px}.zoom p{width:100%;margin:0}
.icons .taskbar{grid-column:1/-1}
.taskbar{height:48px;display:flex;align-items:center;justify-content:center;gap:4px;border-radius:6px}
.taskbar.dark{background:#202020;box-shadow:inset 0 1px #2b2b2b}.taskbar.light{background:#f3f3f3;box-shadow:inset 0 1px #e5e5e5}
.taskbar .tile{width:40px;height:40px;display:grid;place-items:center;border-radius:4px;position:relative}
.taskbar .tile.run::after{content:"";position:absolute;bottom:2px;left:50%;width:16px;height:3px;margin-left:-8px;border-radius:2px;background:#888}
.taskbar.dark .tile.run{background:rgba(255,255,255,.06)}.taskbar.light .tile.run{background:rgba(0,0,0,.05)}
.console{border-radius:6px;overflow:hidden;outline:1px solid var(--line);margin-bottom:16px;font-size:14px;line-height:20px;color:#ededed}
.caption{height:32px;background:#121212;display:flex;align-items:center;gap:8px;padding-left:10px;font-size:12px;color:#ededed}.caption i{flex:1}
.cb{width:46px;height:32px;display:grid;place-items:center;font-weight:400;color:#d6d6d6;font-size:11px}
.appbar{height:48px;background:#121212;border-bottom:1px solid #333;display:flex;align-items:center;gap:8px;padding:0 16px;white-space:nowrap;overflow:hidden}
.brand{display:flex;align-items:center;gap:8px;margin-right:16px;cursor:pointer;color:#ededed}.tb-word{display:block}
.tab{padding:6px 8px;border-radius:4px;color:#d6d6d6}.tab.on{color:#ededed;font-weight:600}.tab kbd,.search kbd{font:12px var(--font);color:#a6a6a6;margin-left:6px}
.grow{flex:1}.search{width:280px;height:32px;display:flex;align-items:center;justify-content:space-between;padding:0 10px;background:#282828;border:1px solid #333;border-radius:4px;color:#d6d6d6;flex:none}
.clock{font-weight:600;font-variant-numeric:tabular-nums}
.down{margin:0;padding-left:18px;color:var(--t2)}.down li{margin-bottom:8px}
.reco{padding:96px 0;border-top:1px solid var(--line)}.reco h2{font-size:40px;line-height:48px}.reco .cols{border:0;padding-top:24px}
.reco p,.reco li{color:var(--t2);max-width:62ch}.reco ol{padding-left:20px}.reco li{margin-bottom:10px}
.ruled{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:24px;margin-top:24px}.ruled figure{margin:0;display:grid;grid-template-columns:56px 1fr;gap:16px;align-items:start}
.ruled svg{width:56px;height:56px;background:#121212;border-radius:6px;fill:#a6a6a6}.ruled b{display:block;font-weight:600;color:var(--t1)}.ruled span{font-size:13px;line-height:20px;color:var(--t3)}
footer{border-top:1px solid var(--line);padding:32px 0 64px;color:var(--t3);font-size:13px}

/* ---------- motion ----------
   A Cue      0 top line wipes in · 90 bottom line · 180 middle line, its point lands last at 740 · 640 the mark pulls back and goes · 700 name wipes in · rest 1340
   B Banner   0 pole rises · 280 panel unfurls from the pole, overshoots about 3 % · 860 the line is cut · 1000 letters rise, 28 ms apart · rest 1740
   C Wall     0 light enters at the far edge and sweeps to the near edge (820) while the wall turns (900) · 420 first line dissolves in · 560 second · 860 "my" · 1000 "Presenter" · rest 1560
   Title bar  A 520 ms lines step forward (0, 80, 160 ms apart) · B 480 ms the line is erased and written again · C 700 ms the lines dissolve into the next pair */
.play .a-band{animation:a-wipe 420ms var(--out) both}.play .a-3{animation-delay:90ms}
.play .a-2{animation:a-wipe 560ms var(--out) 180ms both}
.play .a-go{animation:a-cue 520ms var(--move) 640ms both}.play .a-word{animation:a-word 640ms var(--out) 700ms both}
@keyframes a-wipe{from{clip-path:inset(0 100% 0 0);transform:translateX(-4px)}to{clip-path:inset(0 0 0 0);transform:none}}
@keyframes a-cue{0%{transform:none}30%{transform:translateX(-3px)}70%{transform:translateX(2px)}100%{transform:none}}
@keyframes a-word{from{clip-path:inset(0 100% 0 0);transform:translateX(-10px)}to{clip-path:inset(0 0 0 0);transform:none}}
.b-pole{transform-box:fill-box;transform-origin:50% 100%}.b-panel,.b-slot{transform-box:fill-box;transform-origin:0 50%}
.play .b-pole{animation:b-rise 480ms var(--out) both}.play .b-panel{animation:b-unfurl 580ms var(--settle) 280ms both}
.play .b-slot{animation:b-write 320ms var(--out) 860ms both}.play .b-g{animation:b-letter 480ms var(--out) calc(1000ms + var(--i) * 28ms) both}
@keyframes b-rise{from{transform:scaleY(0)}}@keyframes b-unfurl{from{transform:scaleX(0)}}@keyframes b-write{from{transform:scaleX(0)}}
@keyframes b-letter{from{opacity:0;transform:translateY(260px)}}
.c-turn{transform-box:fill-box;transform-origin:100% 50%}
.play .c-sweep{animation:c-sweep 820ms var(--out) both}.play .c-turn{animation:c-turn 900ms var(--move) both}
.play .c-line{animation:c-fade 380ms var(--out) 420ms both}.play .c-l2{animation-delay:560ms}
.play .c-run{animation:c-rise 560ms var(--out) 860ms both}.play .c-r2{animation-delay:1000ms}
@keyframes c-sweep{from{transform:translateX(-50px)}}@keyframes c-turn{from{transform:scaleX(.9)}}@keyframes c-fade{from{opacity:0}}
@keyframes c-rise{from{opacity:0;transform:translateY(220px)}}
.m-a{transform-box:fill-box}.m-b{transform-box:fill-box;transform-origin:0 50%}.m-co{opacity:0}
.play .m-a{animation:m-step 360ms var(--move) both}.play .m-3{animation-delay:80ms}.play .m-2{animation-delay:160ms}
@keyframes m-step{0%,100%{transform:none}45%{transform:translateX(1.5px)}}
.play .m-b{animation:m-rewrite 480ms both}@keyframes m-rewrite{0%{transform:none;animation-timing-function:var(--in)}35%{transform:scaleX(0);animation-timing-function:var(--out)}100%{transform:none}}
.play .m-cn{animation:c-fade 420ms var(--out) 280ms both}.play .m-co{animation:m-old 280ms var(--in) both}@keyframes m-old{from{opacity:1}to{opacity:0}}
:root[data-motion=reduce] .play *,:root[data-motion=reduce] .play{animation:none!important}
@media (prefers-reduced-motion:reduce){:root:not([data-motion=full]) .play *{animation:none!important}}
@media (max-width:1000px){.wrap{padding:0 20px}.compare{grid-template-columns:minmax(0,1fr)}.compare .rl{display:none}.cols{grid-template-columns:minmax(0,1fr);gap:20px}
  .lockups{grid-template-columns:minmax(0,1fr)}.spec{overflow-x:auto}.cover img{width:88px;height:88px}
  .ch-head{grid-template-columns:1fr}.intro{grid-template-columns:1fr}.cover{justify-content:flex-start}.letter{font-size:64px;line-height:56px}.intro h1{font-size:40px;line-height:44px}.ruled{grid-template-columns:1fr}.icons{grid-template-columns:1fr}.big256{grid-row:auto}
  .appbar .tab:not(.on),.appbar .search{display:none}}
@media (max-width:700px){.bar nav{display:none}.intro{padding-top:56px}}
</style>
</head>
<body>
<div class="bar"><div class="wrap"><nav aria-label="Directions">${KEYS.map((k, i) => `<a href="#${k}">${'ABC'[i]} ${COPY[k].title}</a>`).join('')}<a href="#choose">Choice</a></nav><span class="sp"></span>
<button type="button" id="replay">Replay all</button><span class="switch"><span id="rm-l">Reduce motion</span><button type="button" id="rm" aria-pressed="false" aria-labelledby="rm-l"></button></span></div></div>
<main>
<div class="wrap">
<section class="intro"><div><h1>Three directions for the myPresenter brand</h1>
<p><strong>The owner chose A, Cue, on 2026-12-11.</strong> It is now the app icon in the taskbar, the mark in the console’s title bar, the animation while the app waits for the core, the installer images and the documentation; the finished files are in docs/brand/final. B and C stay on this page as the record of the choice.</p>
<p>All three are built on the same 48-unit grid, exported by the same script, and shown here at the sizes Windows uses.</p>
<p>Inside the console’s own bars the mark is always plain light grey, because there red means on air, green means next and blue means selected. Brand colour lives in the app icon (which Windows also shows in the window caption), the splash and the documents.</p></div>
<div class="cover">${KEYS.map((k, i) => `<figure><img src="${png(k, 256)}" width="112" height="112" alt="${COPY[k].title} app icon"><figcaption>${'ABC'[i]} ${COPY[k].title}</figcaption></figure>`).join('')}</div></section>
<section class="compare" aria-label="The three directions side by side">
${compareRow('', KEYS.map((k, i) => `<div class="head"><a href="#${k}"><h2>${'ABC'[i]} ${COPY[k].title}${k === CHOSEN ? '<span class="chosen">Chosen</span>' : ''}</h2></a><p>${COPY[k].idea.split('. ')[0]}.</p></div>`))}
${compareRow('Splash', KEYS.map((k) => `<div class="stage" data-replay tabindex="0" aria-label="Replay ${COPY[k].title}">${splash(k)}</div>`))}
${compareRow('Taskbar, dark', KEYS.map((k) => taskbar(k, 'dark')))}
${compareRow('Taskbar, light', KEYS.map((k) => taskbar(k, 'light')))}
${compareRow('Title bar', KEYS.map((k) => `<div class="console"><div class="appbar"><span class="brand" data-micro>${microMark(k, 16)}${wordInline(k, 14)}</span><span class="tab on">Show</span></div></div>`))}
${compareRow('16, 24, 32, 48 px', KEYS.map((k) => `<div class="sizes">${[16, 24, 32, 48].map((s) => `<img src="${png(k, s)}" width="${s}" height="${s}" alt="${s} px">`).join('')}</div>`))}
</section>
</div>
<div class="wrap">${KEYS.map(chapter).join('')}</div>
<div class="wrap"><section class="reco" id="choose" aria-labelledby="choose-h"><h2 id="choose-h">Chosen: A, Cue</h2>
<div class="cols"><div class="text">
<p><strong>The owner chose A on 2026-12-11.</strong> The recommendation below was B; it stays here as the record.</p>
<p>Banner is the only one of the three that means something on more than one level without putting a sacred symbol into a production tool’s taskbar: P for Presenter, a screen raised for the room, and the banner the people gather around. Its silhouette holds at 16 px, and its gradient passes 3:1 on both Windows taskbars without a plate (at least ${RB.light} on light and ${RB.dark} on dark). For deuteranopes any violet drifts toward blue: its nearest tally colour is the selection blue at ${RB.near}, one more reason the violet never enters the console.</p>
<p>What it costs: a letter rather than a picture, a P beside PowerPoint’s P, and a colour that is fashionable now. If those weigh more than the meaning, A is the safer choice: the crispest icon of the three and the closest to the console itself.</p>
</div><div class="spec"><h3>The questions, settled</h3><ol>
<li>Which direction: A, Cue.</li>
<li>Family or tool: a tool beside vMix and OBS (A has no gold).</li>
<li>Scripture in the mark: no, the mark speaks about the work.</li>
<li>GKBJ seal on the splash or About window: no (default until the owner says otherwise).</li>
<li>Spelling: myPresenter, lower-case m and capital P, in every language (default).</li></ol></div></div>
<h3 style="margin-top:56px">Ruled out on the way</h3><p class="small">Sketched on the same grid and dropped after looking at them at 16 to 48 px. Full reasoning in the README.</p>
<div class="ruled">${RULED.map(([n, why, body]) => `<figure><svg viewBox="0 0 48 48" aria-hidden="true">${body}</svg><figcaption><b>${n}</b><span>${why}</span></figcaption></figure>`).join('')}</div>
</section></div>
</main>
<footer><div class="wrap">Built from docs/brand/directions by tools/brand-page.mjs; the final set is docs/brand/final. Taskbar fills are WinUI’s base colours (#202020 dark, #f3f3f3 light), not samples from the church PC. Sources and reasoning: docs/brand/README.md.</div></footer>
<script>
(() => {
  const root = document.documentElement, rm = document.getElementById('rm');
  const reduce = () => root.dataset.motion === 'reduce' || (root.dataset.motion !== 'full' && matchMedia('(prefers-reduced-motion: reduce)').matches);
  rm.setAttribute('aria-pressed', String(reduce()));
  function play(el) { el.classList.remove('play'); el.getBoundingClientRect(); el.classList.add('play'); }
  const all = () => document.querySelectorAll('[data-replay] svg, [data-micro]').forEach(play);
  document.querySelectorAll('[data-replay]').forEach((s) => {
    const go = () => play(s.querySelector('svg'));
    s.addEventListener('click', go);
    s.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); go(); } });
  });
  document.querySelectorAll('[data-micro]').forEach((m) => m.addEventListener('click', () => play(m)));
  document.getElementById('replay').addEventListener('click', all);
  rm.addEventListener('click', () => { root.dataset.motion = reduce() ? 'full' : 'reduce'; rm.setAttribute('aria-pressed', String(reduce())); all(); });
  // Splashes play once when they come into view; the title bars once on load.
  const io = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) { play(e.target.querySelector('svg')); io.unobserve(e.target); } }), { threshold: 0.5 });
  document.querySelectorAll('[data-replay]').forEach((s) => io.observe(s));
  document.querySelectorAll('[data-micro]').forEach(play);
})();
</script>
</body>
</html>
`;
writeFileSync(ROOT + 'showcase/index.html', page);
console.log('showcase/index.html', (page.length / 1024).toFixed(0), 'KB');
