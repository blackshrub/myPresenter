// Run "node marketing/build.mjs <preview-directory>" then serve the directory at /.
// Rendering both languages here keeps search, navigation and content independent of JS.
import { cpSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { icon } from './icons.mjs'
import { readDownloads, renderDownload } from './download.mjs'
import { comparePages, featurePages, guideHome, remoteStores, renderFeatures, repository } from './features-page.mjs'
import { featureCount } from './features.mjs'
import { remotePage } from './remote.mjs'
import { renderTrial } from './trial.mjs'
import { guidePages } from './guide-page.mjs'
import { comparePage } from './compare-page.mjs'
import { appSchema, faqSchema, organization } from './schema.mjs'
import { announce } from './discovery.mjs'
import { benchmarks, boothViews, demos, formats, methods, ministryApps, questions, specs } from './content.mjs'

const origin = 'https://mypresenter.gkbj.org'
const app = 'https://presenter.gkbj.org/'
const plan = 'https://plan.gkbj.org/'
const source = fileURLToPath(new URL('.', import.meta.url))
const out = resolve(process.argv[2] || join(source, 'dist'))
// Embed the small identity marks and styles so the first paint needs no
// secondary CSS or logo requests, even when several operators share an IP.
const asset = name => readFileSync(join(source, 'assets', name))
const svg = name => 'data:image/svg+xml;base64,' + asset(name + '.svg').toString('base64')
const brand = `<img src="${svg('mypresenter')}" width="164" height="29" alt="myPresenter">`
const css = asset('site.css').toString()
const lines = xs => xs.join('\n')
const deflist = rows => `<dl>${lines(rows.map(([term, description]) =>
    `<div><dt>${term}</dt><dd>${description}</dd></div>`))}</dl>`

// Before/after figures from docs/perf/gpu-contention.md, run 4 (steady vs before).
function comparison(t) {
  const pairs = [
    [t('Kerja per frame, lirik diam · median','Frame processing, static lyrics · median'), 28.9, 2.0, 'ms'],
    [t('Kerja per frame, lirik diam · p99','Frame processing, static lyrics · p99'), 41.8, 14.8, 'ms'],
    [t('Kerja per frame, lirik di atas video · median','Frame processing, lyrics over video · median'), 34.2, 11.8, 'ms'],
    [t('Kerja per frame, lirik di atas video · p99','Frame processing, lyrics over video · p99'), 51.9, 19.9, 'ms'],
    [t('GPU (SM), lirik diam','GPU (SM), static lyrics'), 9.3, 0.8, '%'],
    [t('GPU (SM), lirik di atas video','GPU (SM), lyrics over video'), 10.9, 7.8, '%']
  ]
  const formatted = (n,unit) => t(n.toFixed(1).replace('.',','),n.toFixed(1)) + (unit === 'ms' ? ' ms' : '%')
  return `<section class="results">
    <h3>${t('Dampak optimasi pada tiga output NDI', 'Optimisation across three NDI outputs')}</h3>
    <p>${t('Perbandingan internal sebelum dan sesudah pengiriman NDI dipisah dan frame yang sama dipakai ulang. Untuk tiap baris, panjang penuh menunjukkan nilai awal. Bagian biru menunjukkan nilai setelah optimasi.',
      'Internal comparison before and after moving NDI delivery off the frame thread and reusing unchanged frames. Each full bar represents the original value. The blue portion shows the value after optimisation.')}</p>
    <dl>${lines(pairs.map(([name,a,b,unit])=>`<div>
      <dt>${name}</dt><dd>
        <span class="sr">${t('Sebelum', 'Before')}</span>${formatted(a,unit)}
        ${icon('arrow')}<span class="sr">${t('Sesudah', 'After')}</span><strong>${formatted(b,unit)}</strong>
        <meter value="${b}" min="0" max="${a}" aria-hidden="true"></meter>
      </dd>
    </div>`))}</dl>
  </section>`
}

// English is the language of the plain addresses (owner, 24 Dec 2026). Indonesian lives under /id/.
const pages = {id: ['/id/', '/id/misi/', '/id/coba/'], en: ['/', '/mission/', '/try/']}

// Only a paired stable release supplies a public download manifest.
const downloads = process.argv[3] ? readDownloads(process.argv[3]) : null
if (downloads) for (const paths of Object.values(pages)) paths.push(paths[0] + 'download/')

function render(lang, standalone) {
  const download = pages[lang][3]
  const t = (id, en) => lang === 'id' ? id : en
  const altLang = t('en', 'id')
  const [home,sharePath] = pages[lang]
  const route = standalone ? 1 : 0
  const url = pages[lang][route]
  const missionTitle = t('Misi digital GKBJ', 'GKBJ digital mission')
  const siteName = standalone ? missionTitle : 'myPresenter'
  const theme = standalone ? '#f5f6fa' : '#06070b'
  const title = standalone ? t('Misi digital GKBJ: Empat aplikasi gratis untuk gereja',
    'GKBJ digital mission: Four free apps for churches') : t('myPresenter: Aplikasi presentasi gereja gratis, open source',
                  'myPresenter: Free, open-source church presentation software')
  const description = standalone ? t(
    'Kenali myGKBJ, myPastoral, myLapor, dan myPresenter. Empat aplikasi gratis untuk menyambut jemaat, mendampingi mereka, menangani laporan, dan menayangkan ibadah.',
    'Meet myGKBJ, myPastoral, myLapor and myPresenter. Four free apps for welcoming visitors, pastoral care, issue tracking and worship presentation.') : t(
    'Aplikasi gratis untuk menayangkan lirik lagu, ayat Alkitab, slide khotbah, dan video di setiap layar gereja. Untuk Windows dan Mac, dengan NDI untuk OBS dan vMix.',
    'Free church presentation software for Windows and Mac. Show song lyrics, Bible verses, sermon slides and video on every screen, with NDI for OBS and vMix.')
  const watch = t('Tonton demo', 'Watch demo')
  const start = t('Buka myPresenter Web', 'Open myPresenter Web')
  const getApp = t('Unduh', 'Download')
  const downloadLink = download ? `<a class="button primary get-app" href="${download}">${icon('download')} ${getApp}</a>` : ''
  const top = t('Kembali ke atas', 'Back to top')
  const nav = [
    [featurePages[lang], t('Fitur', 'Features')], ['myplan', 'myPlan'], ['remote', 'Remote'], ['fitur', 'Demo'],
    ['siaran', t('Siaran','Broadcast')], ['engine', 'Engine'],
    [guideHome[lang], t('Panduan', 'Guide')], ['panduan', 'FAQ'], [repository, 'GitHub']
  ]
  const portfolio = ministryApps(t, home)
  const heading = standalone ? 'h1' : 'h2'
  const appHeading = standalone ? 'h2' : 'h3'
  const mission = `<section class="section mission" id="misi-digital" aria-labelledby="mission-heading">
    <div class="wrap">
      <header>
        <p class="eyebrow">${missionTitle}</p>
        <${heading} id="mission-heading">${t('Empat aplikasi gratis untuk gereja', 'Four free apps for churches')}</${heading}>
        <p>${t('GKBJ membagikan empat aplikasi ini untuk membantu pelayanan gereja sepanjang pekan.',
          'GKBJ shares these apps to help churches serve their communities throughout the week.')}</p>
      </header>
      <ul class="portfolio" role="list">
        ${lines(portfolio.map(({name,url,logo,text})=>{
          const onThisPage = !standalone && url === home
          return `<li>
          <a href="${onThisPage ? '#fitur' : url}" aria-labelledby="app-${name}" aria-describedby="about-${name}">
            <img src="${logo.endsWith('.svg') ? svg(logo.slice(0,-4)) : '/assets/' + logo}" width="64" height="64" alt="" loading="${standalone ? 'eager' : 'lazy'}">
            <${appHeading} id="app-${name}">${name} ${icon(onThisPage ? 'up' : 'launch')}</${appHeading}>
            <p id="about-${name}">${text}</p>
          </a>
        </li>`
        }))}
      </ul>
      ${standalone ? '' : `<div class="mission-share">
        <a href="${sharePath}">${new URL(origin).host}${sharePath}</a>
        <button type="button" hidden>
          ${icon('copy')}${icon('check')}
          <span aria-live="polite">${t('Salin tautan','Copy link')}</span>
        </button>
      </div>`}
    </div>
  </section>`
  const apps = portfolio.map(({name,url,text})=>({
    '@type':'SoftwareApplication',name,url:new URL(url,origin).href,description:text,isAccessibleForFree:true
  }))
  const clips = demos(t)
  const faq = questions(t, { trial: pages[lang][2], download, version: downloads?.version, compare: comparePages[lang], guide: guideHome[lang], repository })
  const views = [
    ['audience', 'screen', 'Audience',
      t('Jemaat melihat lirik dalam tampilan layar penuh', 'The congregation sees full-screen lyrics')],
    ['stage', 'stage', 'Stage',
      t('Tim di panggung melihat lirik saat ini, baris berikutnya, dan jam', 'The team on stage sees the current lyrics, the next lines and a clock')],
    ['broadcast', 'camera', 'Broadcast',
      t('Penonton melihat lirik di bagian bawah gambar kamera', 'Viewers see lyrics over the lower third of the camera feed')]
  ]
  const lyrics = t('Dalam setiap langkahku<br>Kasih-Mu menyertai', 'In every step I take<br>Your love goes with me')
  const sources = formats(t)
  const workspaces = boothViews(t)
  const engine = [
    [t('Satu acuan waktu', 'One frame clock'),
      t('Mesin yang kami tulis dengan Rust menggambar setiap layar di kartu grafis dan menyelaraskan pergantian slide, video, dan audio. Pengiriman NDI berjalan di thread terpisah agar kompresi tidak menahan frame berikutnya.',
        'The engine that we wrote in Rust draws every screen on the graphics card and coordinates slide changes, video and audio. A separate thread handles NDI so compression stays out of the frame loop.')],
    [t('Akselerasi video', 'Hardware video decoding'),
      t('Di Mac, Metal dan VideoToolbox menangani tampilan dan video. Di Windows, myPresenter dapat memakai Vulkan Video atau NVIDIA NVDEC sesuai codec, GPU, dan driver.',
        'On Mac, myPresenter uses Metal for rendering and VideoToolbox for video. On Windows, it can use Vulkan Video or NVIDIA NVDEC depending on the codec, GPU and driver.')],
    [t('Render saat gambar berubah', 'Render when the picture changes'),
      t('Saat lirik diam, engine memakai ulang gambar terakhir. Video yang bergerak di Audience tidak memicu render ulang grafis Broadcast yang tetap sama.',
        'The engine reuses the last frame for static lyrics. When video plays on Audience, the engine reuses unchanged graphics on Broadcast.')]
  ]
  const planItems = [
    t('Mulai dari templat. Cari lagu dari judul atau potongan lirik di katalog yang sudah disinkronkan.', 'Start from a template. Find a song by title or lyrics in the synced catalogue.'),
    t('Tambahkan tautan Canva atau Google Drive, unggah PPTX, dan tulis catatan untuk operator.', 'Add a Canva or Google Drive link, upload a PPTX and leave notes for the operator.'),
    t('Saat booth terhubung lagi, periksa <a href="#perencanaan">status kiriman</a> tiap file dan pilih materi yang dipakai di kartu.', 'When the booth reconnects, check each file’s <a href="#perencanaan">delivery status</a> and choose the material to use on the card.')
  ]
  const remoteItems = [
    t('Bekerja lewat internet. Ponselnya boleh memakai data seluler, tanpa Wi-Fi booth.', 'It works over the internet. The phone can use mobile data, without the Wi-Fi of the booth.'),
    t('Kirim slide dari rumah, lalu berlatih dengan catatan pribadi dan timer.', 'Send the slides from home, then rehearse with private notes and a timer.'),
    t('Tombol slide muncul hanya saat gilirannya. Ponsel memberi tahu dua kartu sebelumnya.', 'The slide buttons appear only on their turn. The phone gives notice two cards before.')
  ]
  const appLink = `<a class="button ${download ? 'outline' : 'primary'} launch-app" href="${app}">${start} ${icon('launch')}</a>`
  const planLink = `<a class="button dark" href="${plan}">${t('Buka myPlan Web', 'Open myPlan Web')} ${icon('launch')}</a>`

  const head = `<!doctype html>
<html lang="${lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="theme-color" content="${theme}">
  <title>${title}</title>
  <meta name="description" content="${description}">
  <link rel="canonical" href="${origin}${url}">
  <link rel="alternate" hreflang="id" href="${origin}${pages.id[route]}">
  <link rel="alternate" hreflang="en" href="${origin}${pages.en[route]}">
  <link rel="alternate" hreflang="x-default" href="${origin}${pages.en[route]}">
  <link rel="icon" type="image/svg+xml" href="/assets/icon.svg">
  <link rel="apple-touch-icon" href="/assets/icon-256.png">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="${siteName}">
  <meta property="og:locale" content="${t('id_ID','en_US')}">
  <meta property="og:url" content="${origin}${url}">
  <meta property="og:title" content="${title}">
  <meta property="og:description" content="${description}">
  <meta property="og:image" content="${origin}/assets/${standalone ? 'mission' : 'social'}-${lang}.jpg">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta property="og:image:alt" content="${standalone ? 'myGKBJ, myPastoral, myLapor, myPresenter' : t('Lirik di layar Audience', 'Lyrics on the Audience screen')}">
  <meta name="twitter:card" content="summary_large_image">
  <link rel="preload" as="font" type="font/woff2" href="/assets/inter.woff2" crossorigin>
  ${standalone ? '' : '<link rel="preload" as="image" href="/assets/audience.webp" fetchpriority="high">'}
  <style>${css}</style>
  ${standalone ? '' : '<script>document.documentElement.classList.add("js")</script><script src="/assets/site.js" defer></script>'}
  <script type="application/ld+json">${JSON.stringify({ '@context':'https://schema.org','@graph': standalone
    ? [organization, {'@type':'CollectionPage',name:title,url:origin+url,inLanguage:lang,description,publisher:{'@id':organization['@id']},about:apps}]
    : [organization, {'@type':'WebSite','@id':origin+'/#site',name:siteName,url:origin+url,inLanguage:lang,description,publisher:{'@id':organization['@id']}},
      appSchema({ lang, description, home:origin+url, download:download && origin+download, version:downloads?.version, help:origin+guideHome[lang], features:origin+featurePages[lang] }), faqSchema(faq, origin+url)]
  }).replace(/</g, '\\u003c')}</script>
</head>`

  if (standalone) return `${head}
<body class="collection">
  <header class="collection-top">
    <a class="collection-lang" lang="${altLang}" hreflang="${altLang}" href="${pages[altLang][route]}">${icon('globe')} ${t('English','Bahasa Indonesia')}</a>
  </header>
  <main>${mission}</main>
</body>
</html>`

  return `${head}
<body id="top">
<a class="skip" href="#main">${t('Langsung ke isi','Skip to content')}</a>
<header class="mast">
  <div class="wrap bar">
    <a href="#top" class="logo" aria-label="myPresenter · ${top}">${brand}</a>
    <nav id="navigation" aria-label="${t('Navigasi utama','Main navigation')}">
      ${download ? `<a class="menu-download" href="${download}">${icon('download')} ${getApp} myPresenter</a>` : ''}
      <a class="menu-launch" href="${app}">${start} ${icon('launch')}</a>
      ${lines(nav.map(([anchor,label])=>`<a href="${/^(\/|https:)/.test(anchor) ? '' : '#'}${anchor}">${label}</a>`))}
      <a class="mobile-language" lang="${altLang}" hreflang="${altLang}" href="${pages[altLang][0]}">${icon('globe')} ${t('English', 'Bahasa Indonesia')}</a>
    </nav>
    <div class="bar-end">
      <a class="language" hreflang="${altLang}" lang="${altLang}" href="${pages[altLang][0]}" aria-label="${t('EN · English','ID · Bahasa Indonesia')}">${icon('globe')} ${altLang.toUpperCase()}</a>
      <a class="web-link" href="${app}" aria-label="${start}">myPresenter Web ${icon('launch')}</a>
      ${downloadLink}
      <button type="button" class="toggle" aria-controls="navigation" aria-expanded="false" aria-label="${t('Menu navigasi','Navigation menu')}">${icon('menu')}${icon('close')}</button>
    </div>
  </div>
</header>

<main id="main">
  <section class="hero" aria-labelledby="main-title">
    <div class="wrap intro">
      <div class="intro-copy">
        <p class="eyebrow">${t('Gratis dan open source','Free and open source')}</p>
        <h1 id="main-title">${t('Satu kendali.', 'One cue.')}<br><span>${t('Semua layar.', 'Every screen.')}</span></h1>
        <p class="lede">${t('Aplikasi presentasi gereja untuk Windows dan Mac. Tayangkan lirik, ayat, slide khotbah, dan video untuk jemaat, tim panggung, dan siaran langsung.',
          'Church presentation software for Windows and Mac. Show lyrics, Scripture, sermon slides and video to the congregation, the stage team and your live stream.')}</p>
        <div class="actions">
          ${downloadLink}
          <a class="button ${download ? 'outline' : 'primary'} trial" href="${pages[lang][2]}">${t('Coba tanpa akun','Try as guest')} ${icon('arrow')}</a>
          ${download ? '' : `<a href="/assets/demo/${clips[0].id}.mp4" class="button outline watch" data-demo="0">${icon('play')} ${watch}</a>`}
        </div>
      </div>
    </div>
    <div class="exhibit">
      <div class="scene" aria-hidden="true">
        <div class="view audience">
          <img src="/assets/audience.webp" width="1817" height="866" alt="" fetchpriority="high">
          <span class="lyric">${lyrics}</span>
        </div>
        <div class="view stage">
          <img src="/assets/stage.webp" width="1817" height="866" alt="" fetchpriority="low">
          <div class="prompter">
            <div><span>${t('Dalam Setiap Langkahku', 'In Every Step')}</span><b>09:12</b></div>
            <strong>${lyrics}</strong>
            <span>${t('Saat jalanku gelap<br>Kau menuntun aku','When the path grows dark<br>You lead the way')}</span>
          </div>
        </div>
        <div class="view broadcast">
          <img src="/assets/broadcast.webp" width="1818" height="865" alt="" fetchpriority="low">
          <span class="lower">${lyrics}</span>
        </div>
      </div>
      <fieldset class="view-picker">
        <legend class="sr">${t('Pilih contoh tampilan layar', 'Choose a display example')}</legend>
        ${lines(views.map(([id,graphic,label,caption],i)=>`<label>
          <input type="radio" name="view" value="${id}" ${i ? '' : 'checked '}aria-describedby="description-${id}">
          <span>${icon(graphic)} ${label}</span>
          <small hidden id="description-${id}">${caption}</small>
        </label>`))}
      </fieldset>
    </div>
  </section>

  <div class="capabilities">
    <ul class="wrap">
      ${lines(sources.map(([id,name,hint])=>`<li><a href="#${id}"><img src="/assets/formats/${id}.png" width="36" height="36" alt=""><span><strong>${name}</strong><small>${hint}</small></span></a></li>`))}
    </ul>
  </div>

  <section id="booth" class="section booth">
    <div class="wrap">
      <p class="eyebrow">myPresenter${downloads ? ' ' + downloads.version : ''}</p>
      <h2>${t('Kendali tetap di booth', 'Stay in control at the booth')}</h2>
      <fieldset class="tour">
        <legend class="sr">${t('Jelajahi fitur myPresenter','Explore myPresenter features')}</legend>
        ${lines(workspaces.map(([id,label,title,body],i)=>`<input class="sr" type="radio" name="workspace" id="show-${id}" aria-describedby="about-${id}" ${i ? '' : 'checked'}>
        <label for="show-${id}">${label}</label>
        <div class="workspace">
          <div class="workspace-copy">
            <h3>${title}</h3>
            <p id="about-${id}">${body}</p>
          </div>
          <a href="/assets/booth/${id}-${lang}.webp" data-image="myPresenter · ${label}" aria-label="${t('Perbesar tampilan', 'Enlarge preview')} · ${label}">
            <img width="1366" height="768" src="/assets/booth/${id}-${lang}.webp" loading="lazy" alt="">
            <span>${icon('zoom')}</span>
          </a>
        </div>`))}
      </fieldset>
      <a class="text-link" href="${app}">${start} ${icon('launch')}</a>
    </div>
  </section>

  <section id="myplan" class="section plan">
    <div class="wrap plan-grid">
      <div class="plan-copy">
        <p class="plan-brand"><img src="${svg('myplan')}" width="34" height="34" alt="">myPlan</p>
        <h2>${t('Siapkan ibadah dari mana saja', 'Plan the service from anywhere')}</h2>
        <p>${t('Susun rundown dari ponsel atau laptop, bahkan saat komputer booth belum menyala. myPlan menyimpan perubahan dan mengirimkannya saat myPresenter kembali terhubung.',
            'Build the rundown from a phone or laptop, even when the booth computer is off. myPlan saves your changes and sends them when myPresenter reconnects.')}</p>
        <ul>${lines(planItems.map(x=>`<li>${icon('check')}<span>${x}</span></li>`))}</ul>
        <div class="actions">${planLink}<a href="#remote" class="plan-more">myPresenter Remote ${icon('down')}</a></div>
        <p class="availability"><a href="https://play.google.com/store/apps/details?id=org.gkbj.myplan">${t('myPlan untuk Android','myPlan for Android')}</a> · <a href="https://apps.apple.com/app/id6847911756">${t('untuk iPhone dan iPad','for iPhone and iPad')}</a></p>
      </div>
      <div class="devices">
        <a href="/assets/plan-wide-${lang}.webp" data-image="${t('myPlan · PPTX diterima booth', 'myPlan · PPTX received at the booth')}" class="desktop-device">
          <img width="1843" height="1296" src="/assets/plan-wide-${lang}.webp" loading="lazy" alt="${t('Perbesar contoh tanda terima PPTX di myPlan','Enlarge the PPTX receipt in myPlan')}">
          <span>${icon('zoom')}</span>
        </a>
        <a href="/assets/plan-phone-${lang}.webp" data-image="${t('myPlan Web · Rundown di ponsel','myPlan Web · Rundown on a phone')}" class="phone-device">
          <img width="780" height="1688" src="/assets/plan-phone-${lang}.webp" loading="lazy" alt="${t('Perbesar contoh myPlan Web di ponsel','Enlarge myPlan Web on a phone')}">
          <span>${icon('zoom')}</span>
        </a>
      </div>
    </div>
  </section>

  <section id="remote" class="section remote-app">
    <div class="wrap remote-grid">
      <div>
        <p class="plan-brand"><img src="${svg('icon')}" width="34" height="34" alt="">myPresenter Remote</p>
        <h2>${t('Pembicara memegang slidenya sendiri', 'Speakers hold their own slides')}</h2>
        <p>${t('Aplikasi untuk Android dan iPhone, yang juga terbuka langsung di browser. Pembicara memasukkan kode 4 karakter, tanpa akun.',
            'An app for Android and iPhone that also opens straight in the browser. The speaker enters a 4-character code and needs no account.')}</p>
        <ul>${lines(remoteItems.map(x=>`<li>${icon('check')}<span>${x}</span></li>`))}</ul>
        <div class="actions"><a class="button outline" href="${remoteStores.android}">Google Play ${icon('launch')}</a><a class="button outline" href="${remoteStores.ios}">App Store ${icon('launch')}</a></div>
        <p class="availability">${t('Untuk browser, buka tautan atau QR undangan dari operator. Browser bisa dipakai di semua negara, juga bila toko aplikasi di negara Anda belum menawarkan Remote.', 'For the browser, open the invitation link or QR from the operator. The browser works in every country, also where your app store does not offer Remote yet.')}</p>
      </div>
      <img width="1920" height="1152" src="/assets/features/speakers-${lang}.webp" loading="lazy" alt="${t('Tiga layar myPresenter Remote: menunggu giliran, tombol slide muncul, lalu slide berikutnya', 'Three screens of myPresenter Remote: waiting for the turn, the slide buttons, and the next slide')}">
    </div>
  </section>

  <section id="fitur" class="section demos">
    <div class="wrap">
      <header class="section-heading">
        <p class="eyebrow">${t('Demo myPresenter','myPresenter demos')}</p>
        <h2>${t('Dari Edit ke Live', 'From Edit to Live')}</h2>
        <p>${t('Periksa file, font, dan keterbacaan di Kesiapan. Di Live, tekan Spasi untuk menayangkan slide berikutnya atau putar segmen secara otomatis.',
              'Check files, fonts and readability in Readiness. In Live, press Space for the next slide or let the segment play automatically.')}</p>
      </header>
      <div class="demo-grid">
        ${lines(clips.map(({title,icon:graphic,text,id,time,description},i)=>`
        <article class="example" id="clip-${i}">
          <h3><button type="button" aria-expanded="${!i}" aria-controls="preview-${i}" disabled>
            ${icon(graphic)}<span>${title}</span>${icon('chevron')}
          </button></h3>
          <div id="preview-${i}" class="example-inner">
            <p>${text}</p>
            <a class="play-demo" data-demo="${i}" href="/assets/demo/${id}.mp4" aria-label="${watch} · ${title} · ${time}">
              <span class="play-label">${icon('play')} ${watch} <span>· ${time}</span></span>
              <span class="poster"><img src="/assets/demo/${id}.webp" width="1366" height="768" alt="" loading="lazy">
                <span class="poster-cue">${icon('play')}</span>
              </span>
            </a>
            <span class="video-description" hidden>${description}</span>
          </div>
        </article>`))}
      </div>
    </div>
  </section>

  <section class="section output" id="siaran">
    <div class="wrap output-grid">
      <div>
        <p class="eyebrow">NDI® 6</p>
        <h2>${t('Tampilkan lirik di atas video', 'Show lyrics over live video')}</h2>
        <p>${t('Kirim lirik dengan latar transparan dari myPresenter. Pilih sumber NDI di vMix atau OBS dengan penerima NDI, lalu letakkan di atas gambar kamera.',
          'Send lyrics with a transparent background from myPresenter. Select the NDI source in vMix or OBS with a compatible NDI receiver. Layer the lyrics over your camera feed.')}</p>
        <p>${t('Tampilan jemaat tetap memenuhi layar. Penonton siaran melihat lirik di bagian bawah gambar.',
          'The audience keeps the full-screen layout. Viewers at home see the lyrics in the lower third.')}</p>
        <a class="text-link" href="#ndi">${t('Spesifikasi NDI, OMT, dan audio','NDI, OMT and audio specs')} ${icon('down')}</a>
      </div>
      <div class="comparison">
        <div class="mixer" aria-hidden="true">
          <img src="/assets/broadcast.webp" width="1818" height="865" alt="" loading="lazy">
          <div><strong>${t('Dalam setiap langkahku', 'In every step I take')}</strong>
            <span>${t('In every step I take', 'Dalam setiap langkahku')}</span></div>
        </div>
        <fieldset class="view-picker">
          <legend class="sr">${t('Bandingkan lapisan siaran','Compare broadcast layers')}</legend>
          <label>
            <input type="radio" name="mix" value="camera" checked aria-describedby="mix-composite">
            <span>${icon('camera')} ${t('Hasil di mixer','Mixer output')}</span>
            <small hidden id="mix-composite">${t('Gambar kamera dengan lirik dua bahasa', 'Camera feed with bilingual lyrics')}</small>
          </label>
          <label>
            <input type="radio" name="mix" value="alpha" aria-describedby="mix-alpha">
            <span>${icon('layers')} ${t('Grafis NDI','NDI graphics')}</span>
            <small hidden id="mix-alpha">${t('Lirik dengan latar transparan. Pola kotak menandai area transparan.', 'Lyrics on a transparent background. The checkerboard indicates transparency.')}</small>
          </label>
        </fieldset>
      </div>
    </div>
  </section>

  <section class="section engine" id="engine">
    <div class="wrap engine-grid">
      <div class="die" aria-hidden="true">
        <img src="/assets/engine.webp" width="1448" height="1086" loading="lazy" alt="">
        <img class="brand-mark" src="${svg('cue')}" width="37" height="40" loading="lazy" alt="">
      </div>
      <div class="internals">
        <p class="eyebrow">myPresenter Engine</p>
        <h2>${t('Mesin sendiri.<br>Performa tinggi.', 'Our own engine.<br>High performance.')}</h2>
        ${deflist(engine)}
        <a class="text-link" href="#performa">${t('Lihat hasil uji', 'See benchmarks')} ${icon('down')}</a>
      </div>
    </div>
  </section>

  <section id="performa" class="section performance">
    <div class="wrap">
      <header class="section-heading">
        <p class="eyebrow">${t('Performa','Performance')}</p>
        <h2>${t('Hasil uji engine', 'Engine benchmarks')}</h2>
      </header>
      <dl class="numbers">
        ${lines(benchmarks(t).map(([number,unit,label,note])=>`
        <div><dt>${label}</dt>
          <dd><strong>${number}<span>${unit}</span></strong>${note}</dd>
        </div>`))}
      </dl>
      <p class="lab-note">${t('Uji internal, Desember 2026, di Linux. Pergantian slide diuji di PC Windows. Hasil pada komputer, jaringan, dan layar Anda dapat berbeda.',
        'Internal tests, December 2026, on Linux. The slide changes ran on a Windows PC. Results on your computer, network and displays may vary.')}</p>
      <details id="pengujian" class="method">
        <summary>${icon('pulse')} ${t('Metode dan hasil pengujian', 'Test conditions and results')} ${icon('plus')}</summary>
        ${comparison(t)}
        <div class="benchmark-notes">${lines(methods(t).map(([name,first,last])=>
          `<section><h3>${name}</h3><p>${first}</p><p>${last}</p></section>`))}
          <section class="ndi-test">
            <h3>${t('Gladi pengumuman dengan tiga penerima NDI', 'Announcement rehearsal with three NDI receivers')}</h3>
            <p>${t('Tiga penerima lokal di mesin Linux bersama mengikuti 60 putaran pengumuman pada 1920 × 1080, 30 FPS. Hitung mundur 15 menit selesai dan tayangan terus berjalan. Setiap penerima mencatat 29.196 paket audio berurutan sejak persiapan.',
                   'Three local receivers on a shared Linux machine followed 60 announcement loops at 1920 × 1080, 30 FPS. Playback continued when the 15-minute countdown ended. Each receiver recorded 29,196 consecutive audio packets including setup.')}</p>
            <p>${t('Sejak kartu pertama, setiap penerima mendapat 28.986 frame tanpa gambar hitam. Ada 101 frame terlewat per layar (0,35%). Jeda terpanjang 167 ms. Uji di jaringan produksi dengan perangkat penerima Anda sebelum ibadah.',
                   'From the first card, each receiver got 28,986 frames with no black frames. Each display missed 101 frames (0.35%). The longest gap was 167 ms. Rehearse on your production network with your receivers before the service.')}</p>
          </section>
        </div>
      </details>
    </div>
  </section>

  <section class="section catalogue" id="spesifikasi">
    <div class="wrap split">
      <header>
        <p class="eyebrow">${t('Spesifikasi', 'Specifications')}</p>
        <h2>${t('Fitur dan detail teknis', 'Features and technical details')}</h2>
        <a class="button outline all-features" href="${featurePages[lang]}">${t(`Lihat semua ${featureCount} fitur`, `See all ${featureCount} features`)} ${icon('arrow')}</a>
      </header>
      <div class="expanders">
        ${lines(sources.map(([id,name,,text])=>`<details id="${id}">
          <summary><img src="/assets/formats/${id}.png" width="24" height="24" alt=""><span>${name}</span>${icon('plus')}</summary>
          <p>${text}</p>
        </details>`))}
        ${lines(specs(t).map(([id,graphic,name,rows])=>`<details id="${id}">
          <summary>${icon(graphic)}<span>${name}</span>${icon('plus')}</summary>
          ${deflist(rows)}
        </details>`))}
      </div>
    </div>
  </section>
  <section class="section faq" id="panduan">
    <div class="wrap split">
      <header>
        <p class="eyebrow">FAQ</p>
        <h2>${t('Sebelum mulai', 'Getting started')}</h2>
      </header>
      <div class="expanders">
        ${lines(faq.map(([question,answer])=>`<details>
          <summary><span>${question}</span>${icon('plus')}</summary>
          <p>${answer}</p>
        </details>`))}
      </div>
    </div>
  </section>
  <section class="section open-source" id="open-source" aria-labelledby="open-source-title">
    <div class="wrap split">
      <h2 id="open-source-title">${t('Dibuat terbuka, dan Anda bisa ikut', 'Open source, and open to your help')}</h2>
      <div>
        <p>${t('Kode sumber myPresenter ada di GitHub dengan lisensi GPL-3.0. Gereja mana pun boleh memakai, memeriksa, dan mengubahnya. Laporkan apa yang mengganggu di booth Anda, terjemahkan aplikasinya, uji di komputer Anda, atau kirim perbaikan.',
          'The source code of myPresenter is on GitHub under the GPL-3.0 licence. Any church may use it, read it and change it. Tell us what got in the way at your booth, translate the app, test it on your computer or send a fix.')}</p>
        <div class="actions">
          <a class="button outline" href="${repository}">${t('Buka di GitHub', 'Open on GitHub')} ${icon('launch')}</a>
          <a class="button outline" href="${comparePages[lang]}">${t('Bandingkan dengan aplikasi lain', 'Compare with other software')} ${icon('arrow')}</a>
        </div>
      </div>
    </div>
  </section>
  <section class="finale">
    <div class="wrap">
      <h2>${t('Siap untuk ibadah berikutnya?', 'Ready for your next service?')}</h2>
      <p>${t('Pasang myPresenter di komputer booth. Untuk memantau dari perangkat lain, buka myPresenter Web dengan ID dan kode akses booth.',
        'Install myPresenter on the booth computer. To monitor from another device, open myPresenter Web with the booth access ID and passcode.')}</p>
      <div class="actions">${downloadLink} ${appLink}</div>
    </div>
  </section>

  ${mission}
</main>

<footer>
  <div class="wrap endbar">
    <a href="#top" class="logo" aria-label="myPresenter · ${top}">${brand}</a>
    ${download ? `<a href="${download}">${icon('download')} ${getApp}</a>` : ''}
    <a href="${featurePages[lang]}">${t('Semua fitur','All features')}</a>
    <a href="${guideHome[lang]}">${t('Panduan','Guide')}</a>
    <a href="${comparePages[lang]}">${t('Perbandingan','Compare')}</a>
    <a href="#misi-digital">${t('Misi digital','Digital mission')}</a>
    <a href="${repository}">GitHub</a>
    <a href="${pages[altLang][0]}" lang="${altLang}" hreflang="${altLang}">${icon('globe')} ${t('English', 'Bahasa Indonesia')}</a>
    <a class="to-top" href="#top">${top} ${icon('up')}</a>
  </div>
  <div class="wrap legal">
    <small>© 2026 GKBJ</small>
    <small lang="en"><a href="https://ndi.video/">NDI®</a> is a registered trademark of Vizrt NDI AB.</small>
  </div>
</footer>

<dialog id="viewer" aria-labelledby="viewer-title" aria-describedby="viewer-notes">
  <div class="viewer-bar">
    <h2 id="viewer-title">${t('Pratinjau aplikasi','App preview')}</h2>
    <form method="dialog"><button class="round" aria-label="${t('Tutup', 'Close')}" autofocus>${icon('close')}</button></form>
  </div>
  <div class="viewer-content">
    <video playsinline controls preload="none" hidden aria-labelledby="viewer-title"></video>
    <img alt="" hidden>
  </div>
  <div class="viewer-foot">
    <p id="viewer-notes"></p>
    <div class="clip-nav">
      <button class="round prev" type="button" aria-label="${t('Demo sebelumnya', 'Previous demo')}">${icon('back')}</button>
      <span class="current" aria-live="polite"></span>
      <button class="round next" type="button" aria-label="${t('Demo berikutnya', 'Next demo')}">${icon('chevron')}</button>
    </div>
    <a class="full-size" href="/assets/plan-phone-${lang}.webp" target="_blank" rel="noopener">${t('Buka ukuran asli', 'Open full size')} ${icon('launch')}</a>
  </div>
  <a class="video-file" hidden>${t('Buka file video','Open video file')} ${icon('launch')}</a>
</dialog>
</body>
</html>`
}

cpSync(join(source, 'assets'), join(out, 'assets'), {recursive:true})
cpSync(join(source, '../ui/assets/formats'), join(out, 'assets/formats'), {recursive:true})
const reading = []
for (const [lang,paths] of Object.entries(pages)) {
  const remote = join(out, paths[0], 'remote')
  mkdirSync(remote, {recursive:true})
  writeFileSync(join(remote, 'index.html'), remotePage(lang))
  paths.forEach((path,index) => {
    const dir = join(out, path)
    mkdirSync(dir, {recursive:true})
    writeFileSync(join(dir, 'index.html'), index === 3
      ? renderDownload({ lang, pages, origin, app, brand, downloads })
      : index === 2
      ? renderTrial({ lang, pages, origin, app, brand })
      : render(lang, index === 1))
  })
  mkdirSync(join(out, featurePages[lang]), {recursive:true})
  writeFileSync(join(out, featurePages[lang], 'index.html'), renderFeatures({ lang, pages, origin, app, plan, brand, download: pages[lang][3], version: downloads?.version }))
  const site = { lang, pages, origin, brand, download: pages[lang][3], version: downloads?.version }
  for (const page of [comparePage(site), ...guidePages(site)]) {
    mkdirSync(join(out, page.path), {recursive:true})
    writeFileSync(join(out, page.path, 'index.html'), page.html)
    reading.push(page)
  }
}
// Links and printed codes from before English became the default keep their page. Its canonical link names the new address.
for (const [before, now] of [['en', ''], ['en/mission', 'mission'], ['en/try', 'try'], ['en/remote', 'remote'], ['misi', 'id/misi'], ['coba', 'id/coba'],
  ['en/features', 'features'], ['fitur', 'id/fitur'], ...(downloads ? [['en/download', 'download']] : [])]) {
  mkdirSync(join(out, before), {recursive:true})
  cpSync(join(out, now, 'index.html'), join(out, before, 'index.html'))
}
// The sources of each page date it in the sitemap. The titles are for llms.txt, which is in English.
const kinds = [
  [['marketing/build.mjs', 'marketing/content.mjs'], 'myPresenter', 'What the app does, its screens, test results and answers to common questions'],
  [['marketing/build.mjs', 'marketing/content.mjs'], 'GKBJ digital mission', 'Four free apps for churches'],
  [['marketing/trial.mjs'], 'Sample service', 'A simulation that runs in the browser without an account'],
  [['marketing/download.mjs', 'ui/pubspec.yaml'], 'Download', 'Installers for Windows and Mac']
]
announce(out, origin, [
  ...Object.values(pages).flatMap(paths => paths.map((path, i) => ({ path, sources: kinds[i][0], title: kinds[i][1], summary: kinds[i][2] }))),
  ...Object.values(featurePages).map(path => ({ path, sources: ['marketing/features.mjs', 'marketing/features-page.mjs'], title: 'All features', summary: `${featureCount} features in the order of a service` })),
  ...reading.map(({ source, ...page }) => ({ ...page, sources: [source] }))
], downloads?.version)
