// The measurements shown in the README and on the feature page of mypresenter.gkbj.org, as data and as SVG.
// A number changes here once, with the test it came from in `source`. marketing/readme.mjs writes the README's files.

export const themes = {
  light: { ink: '#14161e', dim: '#535866', line: '#dfe2ea', soft: '#eef0f6', mark: '#4056a0', light: '#aab6e4', before: '#a4a9b6', box: '#f5f6fa', edge: '#c9cedb', warn: '#a3341f' },
  dark: { ink: '#f2f4fb', dim: '#a5aabb', line: '#2e323d', soft: '#1b1e26', mark: '#aebfff', light: '#4d5c96', before: '#646a7a', box: '#16181f', edge: '#3a3f4d', warn: '#ff9d86' }
}
const L = (id, en) => ({ id, en })
export const beforeAfter = { before: L('sebelum', 'before'), after: L('sesudah', 'after') }

// Two kinds: `range` (typical value, the slowest few, the slowest one) and `pair` (before and after).
export const charts = {
  latency: {
    kind: 'range', max: 116, unit: 'ms',
    title: L('Dari tombol Spasi sampai gambar tiba lewat NDI', 'From the Space key to the picture received over NDI'),
    ticks: [[33.4, L('1 frame', '1 frame')], [66.7, L('2 frame', '2 frames')], [100.1, L('3 frame', '3 frames')]],
    rows: [
      { name: L('Layar jemaat', 'Audience'), mid: 74.76, high: 93.08, top: 94.86 },
      { name: L('Siaran (transparan)', 'Broadcast (transparent)'), mid: 80.78, high: 97.78, top: 103.45 }
    ],
    source: L('24 kali tekan di aplikasi web, 1080p 30 fps. Browser, engine, dan penerima NDI di satu komputer Linux, 13 Des 2026.',
      '24 presses in the web app, 1080p at 30 fps. Browser, engine and NDI receivers on one Linux computer, 13 Dec 2026.')
  },
  budget: {
    kind: 'range', max: 38, unit: 'ms', limit: [33.37, L('batas waktu 1 frame', 'time for 1 frame')],
    title: L('Waktu kerja engine untuk satu frame', 'Engine work for one frame'),
    rows: [
      { name: L('Dua jam, tiga layar NDI 1080p', 'Two hours, three 1080p NDI screens'), mid: 12.75, high: 20.21 },
      { name: L('Tiga operator dan video 4K', 'Three operators and a 4K video'), high: 32.38 }
    ],
    highIs: 99,
    source: L('29,97 fps dengan NVIDIA Tesla T4 di Linux. Dalam uji dua jam, 29 dari 215.756 frame terlewat, 13 Des 2026.',
      '29.97 fps on an NVIDIA Tesla T4, Linux. In the two-hour run 29 of 215,756 frames were skipped, 13 Dec 2026.')
  },
  cpu: {
    kind: 'pair', max: 135, unit: '%',
    title: L('Beban CPU engine, dalam persen satu inti', 'Engine CPU load, in percent of one core'),
    rows: [
      { name: L('Dua layar NDI 1080p 60 fps, slide berganti tiap 3 detik', 'Two 1080p60 NDI screens, a new slide every 3 seconds'), before: 121, after: 36 },
      { name: L('NDI menyala, belum ada penerima', 'NDI on, no receiver yet'), before: 49, after: 6 },
      { name: L('Satu slide lagu yang diam', 'A song slide that stands still'), before: 34.4, after: 12.1 }
    ],
    source: L('Server Linux, versi 0.4.21 dan sebelumnya, 11 dan 22 Des 2026.', 'Linux server, version 0.4.21 and earlier, 11 and 22 Dec 2026.')
  },
  size: {
    kind: 'pair', max: 510, unit: 'MB',
    title: L('Ukuran dan memori sejak 0.4.21', 'Size and memory since 0.4.21'),
    rows: [
      { name: L('Terpasang di Windows', 'Installed on Windows'), before: 460, after: 315 },
      { name: L('Berkas pemasang Windows', 'Windows installer'), before: 238, after: 176 },
      { name: L('Memori engine', 'Engine memory'), before: 198, after: 134 }
    ],
    source: L('FFmpeg khusus untuk membaca media, dan Alkitab dimuat saat dipakai. 22 Des 2026.',
      'An FFmpeg built only to read media, and Bibles that load on first use. 22 Dec 2026.')
  }
}

// Whole numbers in the pairs, one decimal in the times, so that "95% within" never rounds down below the measurement.
export const number = (v, lang, unit) => (unit === 'ms' ? Math.ceil(v * 10 - 1e-9) / 10 : Math.round(v)).toLocaleString(lang === 'id' ? 'id-ID' : 'en-GB') + (unit === '%' ? '%' : ' ' + unit)
const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;')
const font = `font-family="-apple-system,'Segoe UI','Noto Sans',Helvetica,Arial,sans-serif"`
const W = 560

// GitHub and the site give no way to measure text here, so long notes break by letter count.
const wrap = (text, limit) => text.split(' ').reduce((lines, word) => {
  if ((lines.at(-1) + ' ' + word).trim().length > limit) lines.push(word)
  else lines[lines.length - 1] = (lines.at(-1) + ' ' + word).trim()
  return lines
}, [''])

// a bar from the baseline, its far end rounded
const bar = (x, y, w, h, fill) => `<path d="M${x} ${y}h${(w - 4).toFixed(1)}a4 4 0 0 1 4 4v${h - 8}a4 4 0 0 1 -4 4h${(4 - w).toFixed(1)}z" fill="${fill}"/>`

export function describe(name, lang) {
  const c = charts[name], n = v => number(v, lang, c.unit)
  return c.title[lang] + '. ' + c.rows.map(r => r.name[lang] + ': ' + (c.kind === 'pair'
    ? `${n(r.before)} ${beforeAfter.before[lang]}, ${n(r.after)} ${beforeAfter.after[lang]}`
    : rangeText(c, r, lang))).join('. ') + '.'
}
export function rangeText(c, r, lang) {
  const n = v => number(v, lang, c.unit), share = c.highIs ?? 95
  return [r.mid && `median ${n(r.mid)}`,
    lang === 'id' ? `${share}% dalam ${n(r.high)}` : `${share}% within ${n(r.high)}`,
    r.top && (lang === 'id' ? `paling lama ${n(r.top)}` : `slowest ${n(r.top)}`)].filter(Boolean).join(' · ')
}

export function svg(name, lang, theme) {
  const c = charts[name], t = themes[theme], x = v => (v / c.max * W), out = []
  const text = (s, tx, ty, size, fill, more = '') => out.push(`<text x="${tx}" y="${ty}" font-size="${size}" fill="${fill}" ${more}>${esc(s)}</text>`)
  text(c.title[lang], 0, 18, 17, t.ink, 'font-weight="600"')
  let y = 34
  if (c.kind === 'pair') {
    out.push(`<rect x="0" y="${y}" width="11" height="11" rx="2.5" fill="${t.before}"/><rect x="82" y="${y}" width="11" height="11" rx="2.5" fill="${t.mark}"/>`)
    text(beforeAfter.before[lang], 17, y + 10, 13, t.dim); text(beforeAfter.after[lang], 99, y + 10, 13, t.dim)
    y += 34
    for (const r of c.rows) {
      text(r.name[lang], 0, y, 14, t.ink); y += 8
      for (const [v, fill, ink] of [[r.before, t.before, t.dim], [r.after, t.mark, t.ink]]) {
        out.push(bar(0, y, x(v), 13, fill))
        text(number(v, lang, c.unit), (x(v) + 8).toFixed(1), y + 11.5, 13.5, ink, ink === t.ink ? 'font-weight="600"' : '')
        y += 15
      }
      y += 22
    }
    y += 2
  } else {
    const top = y; y += 24
    const marks = []
    for (const r of c.rows) {
      text(r.name[lang], 0, y, 14, t.ink); y += 9
      marks.push([r, y]); y += 16 + 19
      text(rangeText(c, r, lang), 0, y - 1, 13, t.dim); y += 32
    }
    const rule = (v, label, ink, more = '') => {
      text(label, x(v).toFixed(1), top + 4, 12, ink, 'text-anchor="middle"')
      for (const [, by] of marks) out.push(`<path d="M${x(v).toFixed(1)} ${by - 5}v26" stroke="${ink}" ${more}/>`)
    }
    for (const [v, l] of c.ticks ?? []) rule(v, l[lang], t.dim, 'stroke-opacity=".45"')
    for (const [r, by] of marks) {
      out.push(bar(0, by, x(r.high), 16, t.light))
      if (r.mid) out.push(bar(0, by, x(r.mid), 16, t.mark))
      if (r.top) out.push(`<path d="M${x(r.high).toFixed(1)} ${by + 8}H${x(r.top).toFixed(1)}M${x(r.top).toFixed(1)} ${by + 2}v12" stroke="${t.light}" stroke-width="2"/>`)
    }
    if (c.limit) rule(c.limit[0], c.limit[1][lang], t.warn, 'stroke-width="2"')
    y -= 2
  }
  for (const line of wrap(c.source[lang], 84)) { text(line, 0, y, 12, t.dim); y += 16 }
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${y - 6}" width="${W}" height="${y - 6}" role="img" aria-label="${esc(describe(name, lang)).replace(/"/g, '&quot;')}" ${font}>${out.join('')}</svg>\n`
}
