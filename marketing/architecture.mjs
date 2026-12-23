// The drawing of the parts, for the README and the feature page.
import { themes } from './charts.mjs'

const texts = {
  en: {
    label: 'The operator app talks to the engine on the booth computer. myPlan, the speaker’s phone and laptop and an operator in the browser reach it through the gateway. The engine draws the Audience, Stage and Broadcast screens.',
    app: ['Operator app', 'Flutter, one source for', 'Windows, macOS, browser'], plan: ['myPlan', 'Expo: Android, iOS, web', 'plan before Sunday'], guest: ['Guest speaker', 'phone or laptop', 'in the browser'],
    gateway: ['Gateway', 'Python. The booth calls out to it, so no port is open at church'],
    local: ['WebSocket', 'Protobuf'], booth: 'Booth computer, in Rust',
    parts: [['api', 'one WebSocket', 'for every client'], ['core', 'live state, checks,', 'recovery, backup'], ['engine', 'songs, Bibles, imports,', 'spelling, SQLite'], ['background', 'backgrounds as', 'data, not video'], ['renderer', 'wgpu: Vulkan, DX12,', 'Metal, NDI, OMT'], ['audio, display', 'sound and windows on', 'the same frame clock']],
    outs: [['Audience', 'LED or projector'], ['Stage', 'this line and the next'], ['Broadcast', 'transparent, OBS or vMix']]
  },
  id: {
    label: 'Aplikasi operator berbicara dengan engine di komputer booth. myPlan, ponsel dan laptop pembicara, dan operator di browser masuk lewat gateway. Engine menggambar layar jemaat, Stage, dan siaran.',
    app: ['Aplikasi operator', 'Flutter, satu sumber untuk', 'Windows, macOS, browser'], plan: ['myPlan', 'Expo: Android, iOS, web', 'menyusun sebelum Minggu'], guest: ['Pembicara tamu', 'ponsel atau laptop', 'lewat browser'],
    gateway: ['Gateway', 'Python. Dihubungi oleh booth, tanpa port terbuka di gereja'],
    local: ['WebSocket', 'Protobuf'], booth: 'Komputer booth, dalam Rust',
    parts: [['api', 'satu WebSocket', 'untuk semua klien'], ['core', 'status Live, periksa,', 'pemulihan, cadangan'], ['engine', 'lagu, Alkitab, impor,', 'ejaan, SQLite'], ['background', 'latar sebagai data,', 'bukan video'], ['renderer', 'wgpu: Vulkan, DX12,', 'Metal, NDI, OMT'], ['audio, display', 'suara dan jendela di', 'jam frame yang sama']],
    outs: [['Jemaat', 'LED atau proyektor'], ['Stage', 'baris ini dan berikutnya'], ['Siaran', 'transparan, OBS atau vMix']]
  }
}
const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;')
export const architecture = (lang, theme) => {
  const t = themes[theme], s = texts[lang], out = []
  const box = (x, y, w, h, fill = t.box, edge = t.edge) => out.push(`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="9" fill="${fill}" stroke="${edge}"/>`)
  const text = (v, x, y, size, fill, more = '') => out.push(`<text x="${x}" y="${y}" font-size="${size}" fill="${fill}" ${more}>${esc(v)}</text>`)
  const line = (d, end = true) => out.push(`<path d="${d}" fill="none" stroke="${t.mark}" stroke-width="1.75" ${end ? 'marker-end="url(#a)"' : ''}/>`)
  const card = (v, x, y, w, h, fill, edge) => { box(x, y, w, h, fill, edge); text(v[0], x + 14, y + 25, 15.5, t.ink, 'font-weight="600"'); v.slice(1).forEach((l, i) => text(l, x + 14, y + 45 + i * 17, 13, t.dim)) }
  card(s.app, 0, 0, 200, 76); card(s.plan, 220, 0, 200, 76); card(s.guest, 440, 0, 200, 76)
  card(s.gateway, 220, 112, 420, 58)
  line('M320 77V109'); line('M540 77V109'); line('M201 52H209V134H217')
  line('M60 77V211'); text(s.local[0], 72, 128, 13, t.dim); text(s.local[1], 72, 145, 13, t.dim); line('M430 171V211')
  box(0, 214, 640, 236, t.soft); text(s.booth, 16, 240, 14, t.dim)
  s.parts.forEach((p, i) => card(p, 16 + (i % 3) * 206, 254 + Math.floor(i / 3) * 94, 196, 82, theme === 'light' ? '#ffffff' : '#23272f'))
  s.outs.forEach((p, i) => { const x = i * 220; line(`M${x + 100} 451V483`); box(x, 486, 200, 58, t.mark, t.mark); const ink = theme === 'light' ? '#ffffff' : '#0c0f18'; text(p[0], x + 14, 511, 15.5, ink, 'font-weight="600"'); text(p[1], x + 14, 531, 12.5, ink) })
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-1 -1 642 547" width="642" height="547" role="img" aria-label="${esc(s.label)}" font-family="-apple-system,'Segoe UI','Noto Sans',Helvetica,Arial,sans-serif"><defs><marker id="a" viewBox="0 0 8 8" refX="6" refY="4" markerWidth="7" markerHeight="7" orient="auto"><path d="M0 .5 7 4 0 7.5z" fill="${t.mark}"/></marker></defs>${out.join('')}</svg>\n`
}
