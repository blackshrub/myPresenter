// The comparison with other church presentation software, /compare/ and /id/perbandingan/.
// Every statement about another product comes from its own site or source code. Read the sources again when you change `checked`.
import { icon } from './icons.mjs'
import { comparePages, featurePages, guideHome, repository } from './features-page.mjs'
import { frame } from './reading.mjs'

export const checked = '2026-12-24'
const products = ['myPresenter', 'FreeShow', 'OpenLP', 'ProPresenter', 'EasyWorship']
const yes = ['Ya', 'Yes'], no = ['Tidak', 'No'], silent = ['Tidak disebut di situsnya', 'Not listed on its site']
// [Indonesian name, English name, then one [Indonesian, English] text for each product]
const table = [
  ['Harga', 'Price', ['Gratis', 'Free'], ['Gratis', 'Free'], ['Gratis', 'Free'], ['$289 per tahun untuk satu komputer', '$289 a year for each seat'], ['Mulai $210 per tahun, menurut jumlah jemaat', 'From $210 a year, by attendance']],
  ['Kode sumber', 'Source code', ['Terbuka, GPL-3.0', 'Open, GPL-3.0'], ['Terbuka, GPL-3.0', 'Open, GPL-3.0'], ['Terbuka, GPL-3.0 atau lebih baru', 'Open, GPL-3.0 or later'], ['Tertutup', 'Closed'], ['Tertutup', 'Closed']],
  ['Sistem', 'Runs on', ['Windows, macOS', 'Windows, macOS'], ['Windows, macOS, Linux', 'Windows, macOS, Linux'], ['Windows, macOS, Linux, FreeBSD', 'Windows, macOS, Linux, FreeBSD'], ['Windows, macOS', 'Windows, macOS'], ['Windows, macOS', 'Windows, macOS']],
  ['Output NDI untuk OBS dan vMix', 'NDI output for OBS and vMix', ['Ya, dengan latar transparan', 'Yes, with transparency'], ['Ya, dengan latar transparan', 'Yes, with transparency'], no, yes, ['Ya, dengan kanal alfa', 'Yes, with an alpha channel']],
  ['SDI dan MIDI', 'SDI and MIDI', ['Tidak ada keduanya', 'Neither'], ['Keduanya', 'Both'], silent, ['Keduanya', 'Both'], ['MIDI, dan ATEM dengan key dan fill', 'MIDI, and ATEM with key and fill']],
  ['Latar bergerak bawaan', 'Moving backgrounds included', ['204, digambar langsung oleh kartu grafis', '204, drawn live by the graphics card'], ['23 efek, dan editor untuk membuat sendiri', '23 effects, and an editor to make your own'], silent, ['Sebagian pustaka ProContent', 'A part of the ProContent library'], ['Lebih dari 52.100 latar dan media di paket Premium', 'More than 52,100 backgrounds and media in the Premium plan']],
  ['Kendali dari ponsel', 'Control from a phone', ['Pembicara memindahkan slidenya sendiri di browser, hanya saat gilirannya', 'Speakers move their own slides in a browser, only on their turn'], ['Remote di browser, Android, dan iOS', 'A remote in a browser, on Android and iOS'], ['Remote di browser, Android, dan iOS', 'A remote in a browser, on Android and iOS'], ['Aplikasi remote', 'A remote app'], ['Aplikasi remote untuk Android dan iOS', 'A remote app for Android and iOS']],
  ['Menyusun ibadah dari rumah', 'Planning from home', ['myPlan, gratis di Android, iPhone, dan browser', 'myPlan, free on Android, iPhone and in a browser'], ['Lewat Planning Center atau ChurchApps', 'Through Planning Center or ChurchApps'], silent, ['Lewat Planning Center', 'Through Planning Center'], ['Planning, masih beta', 'Planning, in beta']],
  ['CCLI SongSelect', 'CCLI SongSelect', ['Salin dan tempel lirik. Tidak ada laporan CCLI', 'Copy and paste the lyrics. No CCLI report'], ['Salin dan tempel lirik. Catatan pemakaian bisa diekspor', 'Copy and paste the lyrics. The usage log can be exported'], ['Impor berkas SongSelect', 'Imports SongSelect files'], ['Impor langsung dan laporan otomatis', 'Direct import and automatic reports'], ['Impor langsung', 'Direct import']],
  ['Pembuat', 'Made by', ['GKBJ Taman Kencana, gereja di Jakarta. Kodenya publik sejak Desember 2026', 'GKBJ Taman Kencana, a church in Jakarta. Its code is public since December 2026'], ['Live Church Solutions, organisasi nirlaba di Amerika. Di GitHub sejak 2021', 'Live Church Solutions, a non-profit in the US. On GitHub since 2021'], ['Komunitas sukarelawan', 'A community of volunteers'], ['Renewed Vision, lebih dari 24 tahun', 'Renewed Vision, for more than 24 years'], ['Softouch Development, lebih dari 25 tahun', 'Softouch Development, for more than 25 years']]
]
const choices = [
  ['myPresenter', ['Cocok jika Anda menayangkan lagu, ayat, dan khotbah dari komputer Windows atau Mac, dan ingin ruang ibadah, panggung, dan siaran punya gambar masing-masing tanpa biaya. Pembicara bisa memindahkan slidenya sendiri dari ponsel. Aplikasi ini masih baru, jadi coba dulu di luar ibadah.',
    'Choose it to show songs, Scripture and sermons from a Windows or Mac computer, with a separate picture for the room, the stage and the stream, at no cost. Speakers can move their own slides from a phone. The app is new, so rehearse with it before a service.']],
  ['FreeShow', ['Cocok jika booth Anda memakai Linux, output SDI, atau MIDI, atau jika Anda ingin aplikasi gratis yang sudah dipakai banyak gereja.',
    'Choose it for a Linux booth, for SDI output or MIDI, or if you want a free app that many churches already use.']],
  ['OpenLP', ['Cocok untuk komputer lama dan kebutuhan sederhana: lagu, ayat, dan gambar di satu proyektor, dengan tampilan panggung di browser.',
    'Choose it for simple needs: songs, Bible verses and pictures on one projector, with a stage view in a browser.']],
  ['ProPresenter', ['Cocok untuk produksi besar yang memerlukan SDI, MIDI, DMX, timecode, dan laporan CCLI otomatis.',
    'Choose it for a large production that needs SDI, MIDI, DMX, timecode and automatic CCLI reports.']],
  ['EasyWorship', ['Cocok jika Anda ingin aplikasi berlangganan dengan SongSelect di dalamnya, pustaka latar yang besar, dan dukungan langsung dari pembuatnya.',
    'Choose it if you want a subscription with SongSelect built in, a large media library and support from its maker.']]
]
const sources = [['FreeShow', 'https://freeshow.app/docs/'], ['OpenLP', 'https://openlp.org/'], ['ProPresenter', 'https://www.renewedvision.com/propresenter/all-features'], ['EasyWorship', 'https://easyworship.com/software/pricing']]

export function comparePage(site) {
  const { lang, origin, download, pages } = site, t = (id, en) => lang === 'id' ? id : en, pick = pair => pair[lang === 'id' ? 0 : 1]
  const title = t('Perbandingan aplikasi presentasi gereja', 'Church presentation software compared')
  const description = t('myPresenter, FreeShow, dan OpenLP gratis dan open source. ProPresenter dan EasyWorship berlangganan. Bandingkan harga, NDI, latar bergerak, dan remote.',
    'myPresenter, FreeShow and OpenLP are free and open source. ProPresenter and EasyWorship are subscriptions. Compare prices, NDI, backgrounds and remotes.')
  const date = new Date(checked).toLocaleDateString(lang === 'id' ? 'id-ID' : 'en-GB', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' })
  const body = crumbs => `  <div class="opening wrap"><nav class="crumbs" aria-label="${t('Lokasi halaman', 'Breadcrumb')}">${crumbs}</nav>
    <h1>${title}</h1>
    <p class="lead">${t('Ada tiga aplikasi presentasi ibadah yang gratis dan open source di sini: myPresenter, FreeShow, dan OpenLP. ProPresenter dan EasyWorship adalah aplikasi berlangganan. Kami membuat myPresenter, jadi kami juga menulis kekurangannya.',
      'Three of these apps are free and open source: myPresenter, FreeShow and OpenLP. ProPresenter and EasyWorship are subscriptions. We make myPresenter, so this page also says what it lacks.')}</p></div>
  <div class="wrap"><div class="versus" role="region" aria-label="${title}" tabindex="0"><table>
    <thead><tr><td></td>${products.map(p => `<th scope="col">${p}</th>`).join('')}</tr></thead>
    <tbody>${table.map(([id, en, ...cells]) => `<tr><th scope="row">${t(id, en)}</th>${cells.map(c => `<td>${pick(c)}</td>`).join('')}</tr>`).join('\n    ')}</tbody>
  </table></div>
  <section class="choice" aria-labelledby="choice"><h2 id="choice">${t('Mana yang cocok untuk gereja Anda?', 'Which one fits your church?')}</h2>
    ${choices.map(([name, text]) => `<div><h3>${name}</h3><p>${pick(text)}</p></div>`).join('\n    ')}
    <div><h3>${t('Pindah dari ProPresenter', 'Moving from ProPresenter')}</h3><p>${t(`myPresenter mengimpor lagu, presentasi, tampilan, dan playlist dari ProPresenter 7, dan F1 sampai F6 tetap mengosongkan layar. <a href="${guideHome.id}pindah-dari-propresenter/">Lihat apa yang sama dan apa yang berbeda</a>.`,
      `myPresenter imports songs, presentations, looks and playlists from ProPresenter 7, and F1 to F6 still clear the screens. <a href="${guideHome.en}from-propresenter/">See what stays the same and what is different</a>.`)}</p></div>
  </section>
  <section class="source" aria-labelledby="try"><h2 id="try">${t('Coba myPresenter', 'Try myPresenter')}</h2>
    <p class="lead">${t('Simulasi ibadah berjalan di browser tanpa akun. Aplikasinya gratis untuk Windows 10 atau 11 dan macOS 13 ke atas.', 'The sample service runs in your browser without an account. The app is free for Windows 10 or 11 and macOS 13 or later.')}</p>
    <p class="links">${download ? `<a class="button primary" href="${download}">${icon('download')} ${t('Unduh gratis', 'Free download')}</a>` : ''}<a class="button" href="${pages[lang][2]}">${t('Coba tanpa akun', 'Try as guest')} ${icon('arrow')}</a><a class="button" href="${featurePages[lang]}">${t('Semua fitur', 'All features')} ${icon('arrow')}</a></p></section>
  <div class="sources"><p>${t(`Diperiksa pada ${date} di situs dan dokumentasi resmi:`, `Checked on ${date} on the official sites and documentation:`)} ${sources.map(([name, url]) => `<a href="${url}">${name}</a>`).join(', ')}. ${t('Harga dalam dolar Amerika untuk pembayaran tahunan.', 'Prices are in US dollars, billed yearly.')} ${t(`Ada yang sudah berubah? <a href="${repository}/issues/new/choose">Beri tahu kami</a>.`, `Has something changed? <a href="${repository}/issues/new/choose">Tell us</a>.`)}</p>
    <p>${t('ProPresenter, EasyWorship, FreeShow, dan OpenLP adalah nama milik pembuatnya masing-masing. myPresenter tidak berafiliasi dengan mereka.', 'ProPresenter, EasyWorship, FreeShow and OpenLP are names of their own makers. myPresenter is not affiliated with them.')}</p></div></div>`
  return { source: 'marketing/compare-page.mjs', path: comparePages[lang], title, summary: description, html: frame({ ...site, paths: comparePages, title, description, body,
    schema: [{ '@type': 'WebPage', name: title, description, url: origin + comparePages[lang], inLanguage: lang, dateModified: checked, about: { '@id': origin + '/#app' }, publisher: { '@id': origin + '/#gkbj' } }] }) }
}
