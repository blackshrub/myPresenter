// The page with every feature, /features/ and /id/fitur/. The features come from features.mjs, the figures from charts.mjs.
import { readFileSync } from 'node:fs'
import { icon } from './icons.mjs'
import { beforeAfter, charts, number, rangeText } from './charts.mjs'
import { chapters, featureCount } from './features.mjs'
import { upcoming } from './upcoming.mjs'

export const featurePages = { id: '/id/fitur/', en: '/features/' }
export const guideHome = { id: '/id/panduan/', en: '/guide/' }
export const comparePages = { id: '/id/perbandingan/', en: '/compare/' }
export const repository = 'https://github.com/blackshrub/myPresenter'
const stores = { android: 'https://play.google.com/store/apps/details?id=org.gkbj.myplan', ios: 'https://apps.apple.com/app/id6847911756' }
export const remoteStores = { android: 'https://play.google.com/store/apps/details?id=org.gkbj.presenter.remote', ios: 'https://apps.apple.com/app/id6848158462' }
export const remoteLinks = lang => lang === 'id'
  ? `<a href="${remoteStores.android}">myPresenter Remote untuk Android</a> · <a href="${remoteStores.ios}">untuk iPhone dan iPad</a> · atau langsung di browser`
  : `<a href="${remoteStores.android}">myPresenter Remote for Android</a> · <a href="${remoteStores.ios}">for iPhone and iPad</a> · or straight in the browser`
const css = readFileSync(new URL('./features.css', import.meta.url), 'utf8')
const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;')

const leads = {
  prepare: ['Susun ibadah dari segmen, kartu, dan slide. Satu rundown bisa dipakai untuk semua ibadah hari itu.',
    'Build the service from segments, cards and slides. One rundown can serve every service of the day.'],
  live: ['Bingkai merah sedang tayang, bingkai hijau berikutnya. Tekan Spasi untuk menayangkan yang hijau.',
    'The red frame is on air and the green one comes next. Press Space to put the green one on air.'],
  safety: ['F1 mengosongkan layar dari halaman mana pun. F9 membantu Anda mencari sebab layar hitam atau suara yang hilang.',
    'F1 clears the screens from any page. F9 helps you find the cause of a black screen or missing sound.'],
  screens: ['Ubah lirik sekali saja. Layar jemaat, Stage, dan Broadcast punya tata letak dan ukuran huruf sendiri.',
    'Edit the lyrics once. The Audience, Stage and Broadcast screens each keep their own layout and type size.'],
  songs: ['Tempel lirik. Aplikasi menemukan bait dan refreinnya, lalu membagi baris sesuai layar Anda. Lagu bisa ditulis dalam 37 bahasa, dengan terjemahan di bawahnya.',
    'Paste the lyrics. The app finds the verses and the chorus and breaks the lines to fit your screens. Songs can be in 37 languages, with a translation below.'],
  backgrounds: ['Kartu grafis Anda menggambar 262 latar bergerak secara langsung, dan 150 di antaranya mengikuti kalender gereja. Anda tidak perlu membeli video latar.',
    'Your graphics card draws 262 moving backgrounds live, and 150 of them follow the church year. There are no video loops to buy.'],
  bible: ['Tekan Ctrl+K, ketik kitab dan ayatnya, lalu tayangkan. Nama kitab dikenali dalam 15 bahasa. Bacaan bertanggapan membedakan bagian pemimpin dan jemaat.',
    'Press Ctrl+K, type the book and verse, and put it on air. The search knows the books in 15 languages. Responsive readings tell the leader’s part from the congregation’s.'],
  design: ['Atur tampilan satu kartu, atau simpan sebagai preset untuk semua lagu.', 'Design one card, or save the design as a preset for all songs.'],
  media: ['PowerPoint, PDF, dan Canva menjadi slide. Video bisa diletakkan di antara dua slide.', 'PowerPoint, PDF and Canva files become slides. A video can go between two slides.'],
  sound: ['Musik satu segmen terus berjalan saat kartunya berganti.', 'The music of a segment plays on while its cards change.'],
  speakers: ['myPresenter Remote ada di Android, iPhone, dan browser. Pembicara memasukkan kode empat karakter, dan tombol slide muncul di ponselnya saat gilirannya tiba.',
    'myPresenter Remote is on Android, iPhone and in the browser. The speaker enters a code of four characters, and the slide buttons appear on their phone when their turn comes.'],
  plan: ['Susun rundown dari rumah dengan myPlan, juga saat komputer booth mati. Booth menerimanya ketika tersambung.',
    'Build the rundown at home with myPlan, also when the booth computer is off. The booth receives it when it connects.'],
  install: ['Pasang sekali di komputer booth. Pembaruan berikutnya datang lewat aplikasi.', 'Install once on the booth computer. Later updates come through the app.'],
  engine: ['Engine menggambar setiap layar di kartu grafis. Semua angka di bawah berasal dari pengujian kami sendiri, dengan mesin dan tanggalnya.',
    'The engine draws every screen on the graphics card. All figures below come from our own tests, with the machine and the date.']
}
// Alternative text of the picture `assets/features/<chapter>-<language>.webp`, and its height at a width of 1920.
const pictures = {
  prepare: [1147, 'Ruang Edit: seluruh rundown sebagai gambar, dan pratinjau kartu yang dipilih', 'The Edit workspace: the whole rundown in pictures and a preview of the selected card'],
  live: [1147, 'Ruang Live: rundown di kiri, slide lagu di tengah, dan tiga layar dengan slide berikutnya di kanan', 'The Live workspace: the rundown on the left, the slides of a song in the middle, and three screens with the next slide on the right'],
  safety: [933, 'Halaman Darurat dengan enam pilihan masalah', 'The Emergency page with six problems to choose from'],
  screens: [1147, 'Editor tata letak menampilkan slide yang sama di tiga layar', 'The layout editor with the same slide on three screens'],
  songs: [1147, 'Lirik yang ditempel, bagian lagunya, dan pratinjau slide', 'Pasted lyrics, their song sections and a preview of the slides'],
  backgrounds: [1147, 'Pustaka latar, diurutkan menurut kalender gereja', 'The background library, in the order of the church year'],
  bible: [1147, 'Ayat di samping slide khotbah: Yohanes 1:5 sedang tayang, dan slide khotbah siap kembali', 'Verses beside the slides of the sermon: John 1:5 on air, and the slide of the sermon ready to come back'],
  design: [1147, 'Editor tata letak dengan menu untuk menambah teks, gambar, dan bentuk', 'The layout editor with a menu to add text, pictures and shapes'],
  media: [807, 'Panel untuk menyusun slide presentasi dan video', 'The panel that arranges the slides of a presentation and videos'],
  speakers: [1152, 'Tiga ponsel: menunggu giliran, tombol slide muncul, lalu slide berikutnya', 'Three phones: waiting for the turn, the slide buttons, and the next slide'],
  plan: [1080, 'myPlan di laptop dan ponsel dengan rundown yang sama', 'myPlan on a laptop and a phone with the same rundown']
}
const entrances = [['fokus', 'Fokus per huruf', 'Focus by letter'], ['jatuh', 'Huruf berjatuhan', 'Falling letters'], ['sapuan', 'Sapuan cahaya', 'Sweep of light'],
  ['buka', 'Buka dari tengah', 'Open from the center'], ['pantul', 'Pantulan kata', 'Bounce by word'], ['gulir', 'Gulir vertikal', 'Vertical scroll']]
const styles = [['patri', 'Kaca patri', 'Stained glass'], ['emas', 'Garis emas', 'Gold lines'], ['balik', 'Siluet bercahaya', 'Backlit silhouette'], ['kertas', 'Kertas berlapis', 'Layered paper'],
  ['lilin', 'Lautan lilin', 'Sea of candles'], ['cakra', 'Cakrawala', 'Horizon'], ['gravir', 'Gravir garis', 'Line engraving'], ['hujan', 'Hujan cahaya', 'Rain of light'],
  ['lorong', 'Lorong lengkung', 'Arched hall'], ['gerhana', 'Lingkar cahaya', 'Ring of light'], ['kaca', 'Kaca bergaris', 'Ribbed glass'], ['ubin', 'Ubin bergambar', 'Picture tiles'],
  ['gradasi', 'Gradasi', 'Gradient'], ['awan', 'Awan', 'Clouds'], ['air', 'Pantulan air', 'Water reflection'], ['batu', 'Batu terbelah', 'Split stone'], ['titik', 'Titik cahaya', 'Points of light'],
  ['pemandangan', 'Pemandangan garis', 'Line landscape'], ['relief', 'Relief garis', 'Line relief'], ['sketsa', 'Sketsa tangan', 'Hand sketch'], ['satugaris', 'Satu garis', 'One line'],
  ['tanaman', 'Tanaman bertinta', 'Plants in ink'], ['pusaran', 'Langit berputar', 'Whirling sky'], ['arsiran', 'Arsiran silang', 'Cross-hatching']]

function chart(name, lang) {
  const c = charts[name], n = v => number(v, lang, c.unit), width = v => `style="width:${(v / c.max * 100).toFixed(2)}%"`, at = v => `style="left:${(v / c.max * 100).toFixed(2)}%"`
  const pair = r => ['before', 'after'].map(k => `<div class="bar ${k}"><i ${width(r[k])}></i><span><b class="sr">${beforeAfter[k][lang]} </b>${n(r[k])}</span></div>`).join('')
  const range = r => `<div class="range" aria-hidden="true"><i ${width(r.high)}></i>${r.mid ? `<i class="mid" ${width(r.mid)}></i>` : ''}${r.top ? `<u ${at(r.top)}></u>` : ''}${c.limit ? `<s ${at(c.limit[0])}></s>` : ''}</div>
          <small>${rangeText(c, r, lang)}</small>`
  const key = c.kind === 'pair' ? `<p class="key"><span class="before">${beforeAfter.before[lang]}</span><span class="after">${beforeAfter.after[lang]}</span></p>`
    : c.limit ? `<p class="key"><span class="limit">${c.limit[1][lang]} (${n(c.limit[0])})</span></p>` : ''
  return `<figure class="chart"><h3>${c.title[lang]}</h3>${key}
        <dl>${c.rows.map(r => `<div><dt>${r.name[lang]}</dt><dd>${c.kind === 'pair' ? pair(r) : range(r)}</dd></div>`).join('')}</dl>
        <figcaption>${c.source[lang]}</figcaption></figure>`
}

export function renderFeatures({ lang, pages, origin, app, plan, brand, download, version }) {
  const t = (id, en) => lang === 'id' ? id : en, other = t('en', 'id'), pick = pair => pair[lang === 'id' ? 0 : 1]
  const url = origin + featurePages[lang], title = t('Semua fitur myPresenter', 'All myPresenter features')
  const description = t(`${featureCount} fitur untuk operator, pembicara, dan tim teknis: lirik, ayat, latar bergerak, tiga layar, remote pembicara, dan myPlan.`,
    `${featureCount} features for operators, speakers and the technical team: lyrics, Scripture, moving backgrounds, three screens, the speaker’s remote and myPlan.`)
  const count = c => c.sections.reduce((n, [, rows]) => n + rows.length, 0)
  const get = download ? `<a class="button primary" href="${download}">${icon('download')} ${t('Unduh gratis', 'Free download')}</a>` : `<a class="button primary" href="${app}">${t('Buka di browser', 'Open in the browser')} ${icon('launch')}</a>`
  const file = id => `/assets/features/${id}-${lang}.webp`
  const picture = c => pictures[c.id] ? `<a class="picture" href="${file(c.id)}" target="_blank" rel="noopener">
        <img src="${file(c.id)}" width="1920" height="${pictures[c.id][0]}" loading="lazy" decoding="async" alt="${pictures[c.id][lang === 'id' ? 1 : 2]}">
        <span>${icon('zoom')}<span class="sr">${t('Buka ukuran asli', 'Open full size')}</span></span></a>` : ''
  const clip = (name, w, h) => `<video src="/assets/features/${name}-${lang}.mp4" poster="/assets/features/${name}-${lang}.webp" width="${w}" height="${h}" muted loop playsinline preload="none" aria-hidden="true"></video>`
  const extra = {
    songs: `<h3>${t('Enam dari 22 cara lirik muncul', 'Six of the 22 ways for lyrics to appear')}</h3>
      <ul class="clips">${entrances.map(([id, a, b]) => `<li>${clip('lyrics-' + id, 640, 360)}<span>${t(a, b)}</span></li>`).join('')}</ul>`,
    backgrounds: `<h3>${t('24 gaya gambar', '24 styles of drawing')}</h3>
      <ul class="styles">${styles.map(([id, a, b]) => `<li><img src="/assets/features/style-${id}.webp" width="480" height="270" loading="lazy" decoding="async" alt=""><span>${t(a, b)}</span></li>`).join('')}</ul>
      <p class="note">${t('Ganti lapisan, warna, dan cahayanya untuk membuat latar sendiri.', 'Change the layers, colours and light to make your own.')}</p>`,
    plan: `<p class="links"><a class="button" href="${stores.android}">${t('myPlan di Google Play', 'myPlan on Google Play')}</a><a class="button" href="${stores.ios}">${t('myPlan di App Store', 'myPlan on the App Store')}</a><a class="button" href="${plan}">${t('Buka myPlan di browser', 'Open myPlan in the browser')}</a></p>
      <p class="note">${t('Admin gereja memberi akses lebih dulu. Untuk saat ini masuknya memakai nomor ponsel Indonesia.', 'An administrator of the church gives access first. Signing in needs an Indonesian phone number for now.')}</p>`,
    speakers: `<p class="links"><a class="button" href="${remoteStores.android}">${t('Remote di Google Play', 'Remote on Google Play')}</a><a class="button" href="${remoteStores.ios}">${t('Remote di App Store', 'Remote on the App Store')}</a></p>
      <p class="note">${t('Remote juga terbuka di browser ponsel, tanpa memasang apa pun, dan di semua negara.', 'Remote also opens in the browser of a phone, with nothing to install, and in every country.')}</p>`,
    install: `<p class="links">${get}</p>`,
    engine: `<div class="charts">${Object.keys(charts).map(name => chart(name, lang)).join('')}</div>`
  }
  const chapter = c => `<section class="chapter" id="${c.id}" aria-labelledby="${c.id}-title">
      <h2 id="${c.id}-title">${esc(pick(c.name))}</h2>
      <p class="lead">${leads[c.id][lang === 'id' ? 0 : 1]}</p>
      <div class="show">${picture(c)}${extra[c.id] ?? ''}</div>
      <button type="button" class="button more" aria-expanded="false" aria-controls="${c.id}-list">${t(`Lihat ${count(c)} fitur`, `See ${count(c)} features`)} ${icon('down')}</button>
      <div class="lists" id="${c.id}-list">${c.sections.map(([name, rows]) => `<div class="group">${c.sections.length > 1 ? `<h3>${esc(pick(name))}</h3>` : ''}
        <dl>${rows.map(r => `<div><dt>${esc(r[lang === 'id' ? 1 : 3])}${upcoming(r[0], version) ? ` <small>${t('Versi berikutnya', 'Next version')}</small>` : ''}</dt><dd>${esc(r[lang === 'id' ? 2 : 4])}</dd></div>`).join('\n        ')}</dl></div>`).join('')}</div>
    </section>`
  const doors = [['live', 'screen', t('Saya operator', 'I run the slides'), t('Kendali Live dan tombol darurat', 'Live control and the emergency keys')],
    ['speakers', 'slides', t('Saya pendeta atau pembicara', 'I preach or speak'), t('Slide dari ponsel atau laptop sendiri', 'Slides from your own phone or laptop')],
    ['engine', 'gpu', t('Saya teknisi', 'I look after the system'), t('Hasil uji, NDI, dan API', 'Test results, NDI and the API')]]
  return `<!doctype html>
<html lang="${lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${title}</title>
  <meta name="description" content="${description}">
  <meta name="theme-color" content="#08090d">
  <link rel="canonical" href="${url}">
  <link rel="alternate" hreflang="id" href="${origin}${featurePages.id}">
  <link rel="alternate" hreflang="en" href="${origin}${featurePages.en}">
  <link rel="alternate" hreflang="x-default" href="${origin}${featurePages.en}">
  <link rel="icon" type="image/svg+xml" href="/assets/icon.svg">
  <link rel="apple-touch-icon" href="/assets/icon-256.png">
  <meta property="og:type" content="website">
  <meta property="og:url" content="${url}">
  <meta property="og:title" content="${title}">
  <meta property="og:description" content="${description}">
  <meta property="og:image" content="${origin}/assets/features/social-${lang}.jpg">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta name="twitter:card" content="summary_large_image">
  <link rel="preload" href="/assets/inter.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="preload" href="/assets/features/cue-${lang}.webp" as="image" fetchpriority="high">
  <style>${css}</style>
  <script>document.documentElement.classList.add('js')</script>
  <script src="/assets/features.js" defer></script>
</head>
<body>
<a class="skip" href="#main">${t('Langsung ke isi', 'Skip to content')}</a>
<header class="top wrap">
  <a class="brand" href="${pages[lang][0]}" aria-label="myPresenter · ${t('Beranda', 'Home')}">${brand}</a>
  <a class="plain" href="${repository}">GitHub</a>
  <a class="plain" lang="${other}" hreflang="${other}" href="${featurePages[other]}" data-language>${icon('globe')} ${t('English', 'Indonesia')}</a>
  ${get}
</header>
<main id="main">
  <div class="hero wrap">
    <div>
      <h1>${t('Semua yang bisa dilakukan myPresenter', 'Everything myPresenter does')}</h1>
      <p class="lead">${t(`${featureCount} fitur, urut dari persiapan sampai ibadah selesai. Gratis untuk Windows dan Mac.`, `${featureCount} features, in the order of a service. Free for Windows and Mac.`)}</p>
      <ul class="doors">${doors.map(([id, graphic, name, text]) => `<li><a href="#${id}">${icon(graphic)}<span><b>${name}</b><small>${text}</small></span>${icon('down')}</a></li>`).join('')}</ul>
    </div>
    <figure class="stagepic">${clip('cue', 1680, 800)}
      <figcaption class="sr">${t('Satu tekan Spasi mengubah layar jemaat, Broadcast, dan Stage sekaligus.', 'One press of Space changes the Audience, Broadcast and Stage screens together.')}</figcaption>
      <button type="button" class="still" hidden data-play="${t('Putar gerakan', 'Play motion')}" data-pause="${t('Jeda gerakan', 'Pause motion')}">${t('Jeda gerakan', 'Pause motion')}</button></figure>
  </div>
  <div class="layout wrap">
    <div class="side">
      <search class="find" hidden><label class="sr" for="find">${t('Cari fitur', 'Search features')}</label>${icon('search')}<input id="find" type="search" placeholder="${t('Cari fitur', 'Search features')}" autocomplete="off" enterkeyhint="search"></search>
      <nav aria-label="${t('Bab', 'Chapters')}"><ul>${chapters.map(c => `<li><a href="#${c.id}">${esc(pick(c.name))} <small>${count(c)}</small></a></li>`).join('')}</ul></nav>
    </div>
    <div class="chapters">
    <p class="result" role="status" data-one="${t('1 fitur cocok', '1 feature found')}" data-many="${t('{n} fitur cocok', '{n} features found')}" data-none="${t('Tidak ada fitur yang cocok. Coba satu kata saja, misalnya “lirik”.', 'No feature found. Try a single word, such as “lyrics”.')}"></p>
    ${chapters.map(chapter).join('\n    ')}
    </div>
  </div>
  <section class="source wrap" aria-labelledby="source-title">
    <h2 id="source-title">${t('Kode sumbernya terbuka', 'The source code is open')}</h2>
    <p class="lead">${t('myPresenter memakai lisensi GPL-3.0. Laporkan masalah, usulkan terjemahan, atau kirim perbaikan. Issue berlabel “good first issue” cocok untuk mulai.',
    'myPresenter has the GPL-3.0 licence. Report a problem, suggest a translation or send a fix. The issues marked “good first issue” are a good start.')}</p>
    <p class="links"><a class="button" href="${repository}">${t('Buka di GitHub', 'Open on GitHub')} ${icon('launch')}</a><a class="button" href="${repository}/labels/good%20first%20issue">Good first issues ${icon('launch')}</a></p>
  </section>
</main>
<footer class="wrap"><a href="${pages[lang][0]}">${t('Beranda', 'Home')}</a><a href="${pages[lang][2]}">${t('Coba tanpa akun', 'Try as guest')}</a>${download ? `<a href="${download}">${t('Unduh', 'Download')}</a>` : ''}<a href="${guideHome[lang]}">${t('Panduan', 'Guide')}</a><a href="${comparePages[lang]}">${t('Perbandingan', 'Compare')}</a>
  <small>© 2026 GKBJ</small><small lang="en"><a href="https://ndi.video/">NDI®</a> is a registered trademark of Vizrt NDI AB.</small></footer>
</body>
</html>
`
}
