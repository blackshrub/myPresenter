import { readFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { icon } from './icons.mjs'

const css = readFileSync(new URL('./trial.css', import.meta.url), 'utf8')
const script = readFileSync(new URL('./assets/trial.js', import.meta.url))
const version = createHash('sha256').update(script).digest('hex').slice(0, 12)

// A small, local simulation. The browser reads the same sample cues that
// visitors see in the rundown. Nothing connects to an operator or a library.
export function renderTrial({lang, pages, origin, app, brand}) {
  const t = (id, en) => lang === 'id' ? id : en
  const alt = t('en', 'id')
  const [home,, path] = pages[lang]
  const title = t('Coba myPresenter tanpa akun', 'Try myPresenter without an account')
  const description = t('Coba tayangkan lirik dan ayat ke Audience, Stage, dan Broadcast. Simulasi ini berjalan di browser tanpa terhubung ke booth.',
    'Preview lyrics and Scripture on Audience, Stage and Broadcast. This simulation runs in your browser without connecting to a booth.')
  const outputs = [
    ['audience', 'screen', 'Audience'],
    ['stage', 'stage', 'Stage'],
    ['broadcast', 'camera', 'Broadcast'],
  ]
  const cues = [
    [t('Pembukaan', 'Welcome'), t('Selamat datang', 'Welcome'), t('Ibadah Minggu', 'Sunday service'),
      t('Pilih Lanjut untuk menampilkan lirik di ketiga layar', 'Select Next to show lyrics on all three screens')],
    [t('Bait 1', 'Verse 1'), t('Hari baru telah tiba', 'A new day begins'), t('Kami datang dengan sukacita', 'We come together with joy'),
      t('Pilih Stage untuk melihat lirik saat ini dan berikutnya', 'Select Stage to see the current and next lines')],
    [t('Reff', 'Chorus'), t('Kami bersyukur bersama', 'We give thanks together'), t('Kasih-Mu menyertai kami', 'Your love is with us'),
      t('Pilih Broadcast. Sembunyikan lirik dengan ikon mata.', 'Select Broadcast. Use the eye icon to hide the lyrics.')],
    [t('Ayat Alkitab', 'Scripture'), t('Maka menangislah Yesus.', 'Jesus wept.'), t('Yohanes 11:35', 'John 11:35'),
      t('Pilih Reff untuk kembali ke lagu atau Lanjut untuk menutup ibadah', 'Select Chorus to return to the song or Next for the closing slide')],
    [t('Penutup', 'Closing'), t('Tuhan memberkati', 'God bless you'), t('Sampai jumpa', 'See you next Sunday'),
      t('Pilih Ulangi untuk mencoba lagi atau Panduan untuk melihat cara pemasangan', 'Select Restart to try again or Guide for setup instructions')],
  ]
  const next = t('Lanjut', 'Next')
  const again = t('Ulangi', 'Restart')
  const prev = t('Sebelumnya', 'Previous')
  const setup = t('Panduan', 'Guide')
  const steps = [
    [t('Pasang di PC booth', 'Install on the booth PC'),
      t('Minta installer Windows dari tim multimedia gereja. Pasang sebelum hari ibadah.', 'Ask your church media team for the Windows installer. Install it before the service.')],
    [t('Hubungkan proyektor', 'Connect a projector'),
      t('Perluas desktop Windows ke proyektor. Pilih Operator untuk monitor di booth dan Audience untuk proyektor.',
        'Extend the Windows desktop to the projector. Assign Operator to the booth monitor and Audience to the projector.')],
    [t('Siapkan ibadah pertama', 'Prepare your first service'),
      t('Di Edit, buat rundown dan tambahkan kartu. Buka Kesiapan dan uji setiap layar sebelum ibadah.',
        'In Edit, create a rundown and add cards. Open Readiness and test each screen before the service.')],
  ]
  return `<!doctype html>
<html lang="${lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>${title}</title>
  <meta name="description" content="${description}">
  <meta http-equiv="Content-Security-Policy" content="connect-src 'none'; base-uri 'none'; form-action 'none'">
  <meta name="theme-color" content="#0b0c10">
  <link rel="canonical" href="${origin}${path}">
  ${['id','en','x-default'].map(code => `<link rel="alternate" hreflang="${code}" href="${origin}${pages[code === 'en' ? 'en' : 'id'][2]}">`).join('\n  ')}
  <meta property="og:title" content="${title}">
  <meta property="og:description" content="${description}">
  <meta property="og:image" content="${origin}/assets/social-${lang}.jpg">
  <meta property="og:url" content="${origin}${path}">
  <link rel="icon" type="image/svg+xml" href="/assets/icon.svg">
  <link rel="apple-touch-icon" href="/assets/icon-256.png">
  <link rel="preload" as="font" type="font/woff2" href="/assets/inter.woff2" crossorigin>
  <style>${css}</style>
  <script src="/assets/trial.js?v=${version}" defer></script>
</head>
<body>
  <header>
    <a class="back" aria-label="${t('Kembali ke myPresenter','Back to myPresenter')}" href="${home}">${icon('back')}${brand}</a>
    <a id="language" hreflang="${alt}" lang="${alt}" aria-label="${t('English','Bahasa Indonesia')}" href="${pages[alt][2]}">${icon('globe')} ${alt.toUpperCase()}</a>
    <button id="setup" aria-haspopup="dialog">${setup} ${icon('chevron')}</button>
  </header>
  <main>
    <noscript>${t('Aktifkan JavaScript untuk mencoba simulasi atau', 'Enable JavaScript to try the simulation or')} <a href="${home}#fitur">${t('tonton demo','watch a demo')}</a>.</noscript>
    <div class="intro">
      <h1>${t('Simulasi ibadah','Sample service')}</h1>
      <p>${t('Simulasi ini tidak terhubung ke booth', 'This simulation runs without a booth connection')}</p>
    </div>
    <div class="screens">
      ${outputs.map(([key, graphic, name], i) => `<section class="output ${key}" data-position="${i}" aria-label="${name}" data-name="${name}">
        <div class="picture">
          <div class="current"><span>${cues[0][1]}</span><span>${cues[0][2]}</span></div>
          ${key === 'stage' ? `<div class="upcoming"><small>${t('Berikutnya', 'Next')}</small><span></span></div>` : ''}
        </div>
        <button class="enlarge" aria-label="${t('Perbesar','Enlarge')} · ${name}" ${i === 0 ? 'disabled' : ''}>
          <span>${icon(graphic)} ${name}</span>
        </button>
        <button class="visibility">
          <span>${icon('eye')}<span>${key === 'broadcast' ? t('Sembunyikan teks','Hide text') : t('Kosongkan','Clear')}</span></span>
          <span hidden>${icon('hidden')}<span>${key === 'broadcast' ? t('Tampilkan teks','Show text') : t('Tampilkan lagi','Restore')}</span></span>
        </button>
      </section>`).join('\n      ')}
    </div>
    <div class="toolbar">
      <div class="guidance">
        <h2 id="step">1 / ${cues.length} · ${cues[0][0]}</h2>
        <p id="hint"
          data-stage="${t('Lirik berikutnya muncul di bawah. Pilih Lanjut untuk menampilkan reff.', 'The next line appears below. Select Next for the chorus.')}"
          data-broadcast="${t('Pilih Sembunyikan teks. Gambar kamera akan tetap terlihat.', 'Select Hide text. The camera feed stays visible.')}" data-restore="${t('Pilih ikon mata yang dicoret untuk menampilkan kembali konten', 'Select the crossed-out eye to restore the content')}">${cues[0][3]}</p>
      </div>
      <div class="controls">
        <button id="previous" disabled aria-label="${prev}" title="${prev} (←)" aria-keyshortcuts="ArrowLeft">${icon('back')}</button>
        <button id="next" aria-keyshortcuts="Space ArrowRight">
          <span>${next} ${icon('arrow')}</span>
          <span hidden>${again} ${icon('restart')}</span>
          <kbd>${t('Spasi','Space')}</kbd>
        </button>
      </div>
    </div>
    <ol aria-label="${t('Urutan slide', 'Slide order')}">
      ${cues.map(([name, first, second, hint], i) => `<li>
        <button class="cue" data-hint="${hint}" ${i === 0 ? 'aria-current="step"' : ''}>
          <span class="cue-label"><span>${i + 1}</span> <strong>${name}</strong>${icon('check')}</span>
          <span class="cue-text"><span>${first}</span><span>${second}</span></span>
        </button>
      </li>`).join('\n      ')}
    </ol>
    <p class="sr" role="status"></p>
  </main>
  <dialog aria-labelledby="setup-title">
    <form method="dialog"><button aria-label="${t('Tutup','Close')}" autofocus>${icon('close')}</button></form>
    <h2 id="setup-title">${t('Siapkan myPresenter','Set up myPresenter')}</h2>
    ${steps.map(([heading, body], i) => `<h3>${i+1}. ${heading}</h3><p>${body}</p>`).join('\n    ')}
    <div class="online">
      <p>${t('Sudah punya ID akses dan kode akses dari operator?', 'Have the access ID and passcode from your operator?')}</p>
      <a href="${app}">${t('Buka myPresenter Web','Open myPresenter Web')} ${icon('launch')}</a>
    </div>
  </dialog>
</body>
</html>`
}
