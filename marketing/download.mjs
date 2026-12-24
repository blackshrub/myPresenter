import { readFileSync } from 'node:fs'
import { icon } from './icons.mjs'

export function readDownloads(path) {
  const data = JSON.parse(readFileSync(path, 'utf8'))
  if (!/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/.test(data.version)) {
    throw Error('A public download requires a stable version')
  }
  for (const os of ['windows', 'macos']) {
    const file = data[os]
    if (!Number.isSafeInteger(file?.bytes) || file.bytes < 1 || !/^[a-f0-9]{64}$/.test(file.sha256)) {
      throw Error('Missing installer size or checksum for ' + os)
    }
  }
  if (typeof data.windows.authenticode !== 'boolean') throw Error('Missing Windows publisher status')
  return data
}

const css = readFileSync(new URL('./download.css', import.meta.url), 'utf8')

export function renderDownload({ lang, pages, origin, app, brand, downloads }) {
  const t = (id, en) => lang === 'id' ? id : en
  const title = t('Unduh myPresenter', 'Download myPresenter')
  const description = t('Pasang sekali di komputer booth. Pembaruan berikutnya langsung dari aplikasi.',
    'Install once on the booth computer. Get future updates in the app.')
  const alt = t('en', 'id')
  const unit = new Intl.NumberFormat(lang, { style: 'unit', unit: 'megabyte', maximumFractionDigits: 1 })
  const version = downloads.version
  function target(os, name, system, suffix) {
    const file = `myPresenter-${version}-${suffix}`
    const label = `${t('Unduh','Download')} .${file.split('.').pop()}`
    const size = unit.format(downloads[os].bytes / 1e6)
    const showPublisher = os === 'windows' && !downloads.windows.authenticode
    const note = showPublisher ? 'publisher' : os === 'macos' ? 'field-test' : ''
    return `<li data-os="${os}">
      <div class="platform">
        ${icon(os === 'macos' ? 'laptop' : 'screen')}
        <div><h2>${name}</h2><p>${system}</p></div>
      </div>
      <a class="installer" href="/download/${file}" download aria-label="${label} ${size} ${t('untuk','for')} ${name}"${note ? ` aria-describedby="${note}"` : ''}>
        ${icon('download')} <span>${label}</span>
        <small>${size}</small>
      </a>
      ${note ? `<p class="note" id="${note}">${showPublisher ? t(
        'Windows dapat menampilkan “penerbit tidak dikenal” atau memblokir pemasangan. Aplikasi memeriksa tanda tangan setiap pembaruan.',
        'Windows may show “Unknown publisher” or block installation. The app checks the signature of each update.'
      ) : t(
        'Uji lapangan Mac dengan proyektor, audio USB, clicker, dan kamera siaran masih tertunda. Uji perangkat Anda sebelum ibadah.',
        'Mac field tests with a projector, USB audio, a clicker and a broadcast camera are pending. Test your equipment before the service.'
      )}</p>` : ''}
    </li>`
  }
  return `<!doctype html>
<html lang="${lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${t('Unduh myPresenter gratis untuk Windows dan Mac', 'Download myPresenter free for Windows and Mac')}</title>
  <meta name="description" content="${t('Aplikasi presentasi gereja gratis dan open source untuk Windows 10, Windows 11, dan macOS 13 ke atas. Pasang sekali, lalu perbarui dari aplikasi.', 'Free, open-source church presentation software for Windows 10, Windows 11 and macOS 13 or later. Install once, then update in the app.')}">
  <meta name="theme-color" content="#08090d">
  <link rel="canonical" href="${origin}${pages[lang][3]}">
  <link rel="alternate" hreflang="id" href="${origin}${pages.id[3]}">
  <link rel="alternate" hreflang="en" href="${origin}${pages.en[3]}">
  <link rel="icon" type="image/svg+xml" href="/assets/icon.svg">
  <meta property="og:title" content="${title}">
  <meta property="og:image" content="${origin}/assets/social-${lang}.jpg">
  <link rel="preload" href="/assets/inter.woff2" as="font" type="font/woff2" crossorigin>
  <style>${css}</style>
  <script src="/assets/download.js" defer></script>
</head>
<body>
  <header><a class="brand" href="${pages[lang][0]}" aria-label="myPresenter · ${t('Beranda','Home')}">${brand}</a>
    <a lang="${alt}" hreflang="${alt}" href="${pages[alt][3]}">${icon('globe')} ${t('English','Indonesia')}</a>
  </header>
  <main>
    <div class="mark" aria-hidden="true"><img src="/assets/icon-256.png" width="112" height="112" alt=""></div>
    <h1>${title}</h1>
    <p class="intro">${description}</p>
    <div class="release">
      <ul>
        ${target('windows','Windows','Windows 10 / 11 · x64','Windows-x64.exe')}
        ${target('macos','Mac','macOS 13+ · Apple silicon &amp; Intel','macOS-Universal.pkg')}
      </ul>
      <details>
        <summary><span>${t('Versi','Version')} ${version}</span>
          <span>${t('Verifikasi berkas','Verify files')} ${icon('chevron')}</span>
        </summary>
        <p>${t('Buka folder unduhan di PowerShell atau Terminal. Jalankan perintah untuk perangkat Anda. Jika hasil SHA-256 berbeda, jangan pasang aplikasi.',
          'Open the download folder in PowerShell or Terminal. Run the command for your device. If the SHA-256 values differ, do not install the app.')}</p>
        <dl>${['windows','macos'].map(os => `<dt>${os === 'windows' ? 'Windows' : 'Mac'}</dt>
          <dd class="command">${os === 'windows' ? `Get-FileHash myPresenter-${version}-Windows-x64.exe` : `shasum -a 256 myPresenter-${version}-macOS-Universal.pkg`}</dd>
          <dd><code>${downloads[os].sha256}</code></dd>`).join('')}</dl>
      </details>
    </div>
    <nav class="web" aria-label="myPresenter">
      <a href="${t('/id/fitur/','/features/')}">${t('Lihat semua fitur','See all features')} ${icon('arrow')}</a>
      <a href="${app}">${t('Buka myPresenter Web','Open myPresenter Web')} ${icon('launch')}</a>
    </nav>
  </main>
</body>
</html>
`
}
