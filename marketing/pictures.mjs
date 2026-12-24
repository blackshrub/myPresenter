// Draws the pictures that show several devices or works together, from pictures in this repository:
//   node marketing/pictures.mjs     docs/readme/{family,wall,myplan,remote}.webp for the README, and
//                                   marketing/assets/features/{speakers,plan,social}-{id,en} for the site
// Needs Google Chrome or Chromium, and ffmpeg with libwebp.
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { createRequire } from 'node:module'

const root = path.join(import.meta.dirname, '..'), out = path.join(root, 'docs/readme'), site = path.join(root, 'marketing/assets/features')
const { chromium } = createRequire(path.join(root, 'apps/myplan/package.json'))('playwright-core')
const chrome = ['/usr/bin/google-chrome', '/usr/bin/chromium'].find(p => fs.existsSync(p))
const types = { webp: 'image/webp', woff2: 'font/woff2', svg: 'image/svg+xml' }
const data = f => `data:${types[f.split('.').pop()]};base64,${fs.readFileSync(path.join(root, f)).toString('base64')}`
const asset = name => data(`marketing/assets/${name}`)

// A phone of 390 x 872 points with a status bar; `tone` is the page's own background behind it.
const phone = (picture, { tone, ink, scale, style = '' }) => `<div class="phone" style="--s:${scale};--tone:${tone};--ink:${ink};${style}">
  <div class="glass"><div class="bar"><b>9:41</b><i class="hole"></i><svg width="44" height="14" viewBox="0 0 44 14"><path d="M0 12 12 0v12zM19 5a9 9 0 0 1 12 0l-6 7z"/><rect x="36" y="1" width="7" height="12" rx="2"/></svg></div>
  <img src="${picture}"></div></div>`
const screen = (picture, width, kind) => `<div class="${kind}" style="width:${width}px"><div class="lid"><img src="${picture}"></div><div class="foot"></div></div>`
const light = { tone: '#fff', ink: '#15181d' }, dark = { tone: '#24292f', ink: '#eef1f4' }

const css = `@font-face{font-family:Inter;src:url(${asset('inter.woff2')})}
*{box-sizing:border-box;margin:0}body{font-family:Inter;color:#f3f5f8;background:transparent}
.card{position:relative;overflow:hidden;border-radius:28px;background:#101216}
.phone{zoom:var(--s);width:414px;padding:12px;border-radius:58px;background:#08090b;box-shadow:0 0 0 2px #5d636c,0 0 0 5px #23272d,0 30px 60px #000a}
.glass{height:872px;border-radius:46px;overflow:hidden;background:var(--tone)}
.bar{height:28px;padding:5px 24px 0;display:flex;justify-content:space-between;align-items:center;color:var(--ink);font-size:14px;position:relative}
.bar svg{fill:currentColor}.hole{position:absolute;left:50%;top:7px;width:17px;height:17px;margin-left:-8px;border-radius:50%;background:#050607}
.glass img{display:block;width:390px}
.lid{padding:12px;border-radius:18px;background:#08090b;box-shadow:0 0 0 2px #5d636c,0 30px 60px #000a}
.lid img{display:block;width:100%;border-radius:7px}
.monitor .foot{height:62px;width:170px;margin:0 auto;background:linear-gradient(#2b3037,#4a515b);clip-path:polygon(22% 0,78% 0,84% 86%,100% 86%,100% 100%,0 100%,0 86%,16% 86%)}
.laptop .lid{border-radius:18px 18px 0 0;margin:0 5%}
.laptop .foot{height:20px;border-radius:3px 3px 22px 22px;background:linear-gradient(#aab1ba,#6e757f);position:relative}
.laptop .foot:after{content:"";position:absolute;left:43%;width:14%;height:7px;border-radius:0 0 8px 8px;background:#5b626b}
.at{position:absolute}.say{position:absolute;text-align:center}.say b{display:block;font-size:30px;font-weight:650;letter-spacing:-.02em}.say span{display:block;margin-top:8px;font-size:21px;color:#aeb6c1}`

const wall = `adven-jendela-penantian natal-malam-di-betlehem epifani-bintang-timur adven-gravir-empat-lilin natal-motif-natal
  natal-kertas-bintang kamis-putih-cawan-di-atas-air jumat-agung-salib-di-tirai paskah-bakung-kertas paskah-ubin-paskah
  kenaikan-lorong-ke-terang kristus-raja-titik-mahkota pentakosta-lidah-api reformasi-mawar-luther kenaikan-lingkar-kemuliaan
  pentakosta-gravir-merpati natal-malam-kudus paskah-fajar-dunia kristus-raja-motif-mahkota kristus-raja-mahkota`.split(/\s+/)

const words = {
  en: { plan: ['myPlan', 'Plan the service at home'], booth: ['myPresenter', 'Run it from the booth'], remote: ['myPresenter Remote', 'Speakers move their own slides'],
    steps: [['Your turn is near', 'The phone vibrates once'], ['Your card is live', 'The slide buttons appear'], ['One tap', 'All screens follow']] },
  id: { plan: ['myPlan', 'Susun ibadah dari rumah'], booth: ['myPresenter', 'Jalankan dari booth'], remote: ['myPresenter Remote', 'Pembicara memegang slidenya'],
    steps: [['Giliran Anda dekat', 'Ponsel bergetar sekali'], ['Kartu Anda tayang', 'Tombol slide muncul'], ['Satu ketuk', 'Semua layar ikut']] }
}
const say = ([a, b], place) => `<div class="say" style="${place}"><b>${a}</b><span>${b}</span></div>`
const family = (l, live) => `<div class="card" style="width:1600px;height:880px;background:radial-gradient(900px 520px at 50% 42%,#2a3350,#101216)">
    <div class="at" style="left:330px;top:64px">${screen(data(live), 940, 'monitor')}</div>
    <div class="at" style="left:70px;top:112px">${phone(asset(`plan-phone-${l}.webp`), { ...light, scale: .68 })}</div>
    <div class="at" style="right:70px;top:112px">${phone(asset(`remote-live-${l}.webp`), { ...dark, scale: .68 })}</div>
    ${say(words[l].plan, 'left:20px;width:382px;top:758px')}${say(words[l].booth, 'left:600px;width:400px;top:758px')}${say(words[l].remote, 'right:20px;width:382px;top:758px')}</div>`
const myplan = l => `<div class="card" style="width:1600px;height:900px;background:linear-gradient(150deg,#dfe8f7,#f3e9dc)">
    <div class="at" style="left:60px;top:52px">${screen(asset(`plan-wide-${l}.webp`), 1130, 'laptop')}</div>
    <div class="at" style="right:90px;top:92px">${phone(asset(`plan-phone-${l}.webp`), { ...light, scale: .84 })}</div></div>`
const remote = l => `<div class="card" style="width:1600px;height:960px;background:radial-gradient(900px 600px at 50% 30%,#1d4a40,#101216)">
    ${['ready', 'live', 'next'].map((n, i) => `<div class="at" style="left:${170 + i * 460}px;top:56px">${phone(asset(`remote-${n}-${l}.webp`), { ...dark, scale: .82 })}</div>`).join('')}
    ${words[l].steps.map((s, i) => say(s, `left:${110 + i * 460}px;width:460px;top:836px`)).join('')}</div>`
// A link preview has no transparent corners and is a JPEG, because some chat apps do not show WebP.
const social = l => `<div style="width:1200px;height:630px;overflow:hidden;background:#101216"><div style="zoom:.75;margin-top:-10px">${family(l, `marketing/assets/features/live-${l}.webp`).replace('border-radius', '')}</div></div>`

const pictures = {
  [path.join(out, 'family.webp')]: [1600, 880, family('en', 'docs/readme/live.webp')],
  [path.join(out, 'wall.webp')]: [1600, 724, `<div class="card" style="width:1600px;height:724px;display:grid;grid-template-columns:repeat(5,1fr);gap:4px;background:#000">
    ${wall.map(n => `<img style="display:block;width:100%;height:178px;object-fit:cover" src="${data(`ui/assets/backgrounds/ready/${n}.webp`)}">`).join('')}</div>`],
  [path.join(out, 'myplan.webp')]: [1600, 900, myplan('en')],
  [path.join(out, 'remote.webp')]: [1600, 960, remote('en')],
  ...Object.fromEntries(['id', 'en'].flatMap(l => [
    [path.join(site, `plan-${l}.webp`), [1600, 900, myplan(l)]],
    [path.join(site, `speakers-${l}.webp`), [1600, 960, remote(l)]],
    [path.join(site, `social-${l}.jpg`), [1200, 630, social(l)]]
  ]))
}

const browser = await chromium.launch({ executablePath: chrome, args: ['--no-sandbox'] })
const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'pictures-'))
await Promise.all(Object.entries(pictures).map(async ([file, [width, height, html]], i) => {
  const page = await browser.newPage({ viewport: { width, height } }), png = path.join(temp, `${i}.png`)
  await page.setContent(`<style>${css}</style>${html}`); await page.evaluate(() => document.fonts.ready)
  await page.screenshot({ path: png, omitBackground: true })
  execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', png, ...(file.endsWith('.jpg') ? ['-q:v', '3'] : ['-c:v', 'libwebp', '-quality', '84', '-compression_level', '6']), file])
  console.log(path.relative(root, file), fs.statSync(file).size)
}))
await browser.close(); fs.rmSync(temp, { recursive: true })
