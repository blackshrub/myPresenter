// The user guide as pages, /guide/ and /id/panduan/. The text is docs/guide/{en,id}, which the app shows too.
import { readFileSync, readdirSync } from 'node:fs'
import { icon } from './icons.mjs'
import { guideHome, repository } from './features-page.mjs'
import { attr, frame } from './reading.mjs'
import { upcoming } from './upcoming.mjs'

const folder = new URL('../docs/guide/', import.meta.url)
// Each file with its address in English and Indonesian, and a picture from assets/features when one shows the subject.
const topics = [
  [['Mulai', 'Get started'], [
    ['21-install', 'install', 'pasang'], ['01-start', 'first-look', 'mulai'], ['00-how-it-works', 'how-it-works', 'cara-kerja'],
    ['23-bring-songs', 'import-songs-and-bibles', 'impor-lagu-dan-alkitab'], ['18-from-propresenter', 'from-propresenter', 'pindah-dari-propresenter']]],
  [['Menyiapkan ibadah', 'Prepare the service'], [
    ['09-plan', 'rundown', 'rundown', 'prepare'], ['13-paste-lyrics', 'make-a-song-from-lyrics', 'buat-lagu-dari-lirik', 'songs'], ['11-edit', 'edit-lyrics', 'ubah-lirik'],
    ['12-spelling', 'spelling', 'ejaan'], ['20-loops', 'slide-timing-and-countdown', 'waktu-slide-dan-hitung-mundur'], ['10-check', 'check-before-the-service', 'periksa-sebelum-ibadah']]],
  [['Menjalankan ibadah', 'Run the service'], [
    ['02-going-live', 'go-live', 'tayang', 'live'], ['03-clearing', 'clear-the-screens', 'kosongkan-layar'], ['08-bible', 'bible-verse-on-screen', 'tayangkan-ayat', 'bible'],
    ['05-messages', 'stage-messages', 'pesan-stage'], ['06-timers', 'stage-timer', 'timer-stage'], ['07-audio', 'background-music', 'musik-pengiring']]],
  [['Layar dan siaran', 'Screens and stream'], [
    ['04-looks-and-stage', 'display-presets', 'preset-tampilan', 'screens'], ['19-auto-look', 'automatic-display-preset', 'preset-otomatis'],
    ['22-obs', 'lyrics-in-obs-and-vmix', 'lirik-di-obs-dan-vmix'], ['24-camera', 'camera-behind-lyrics', 'kamera-di-belakang-lirik'], ['25-midi-osc', 'midi-and-osc', 'midi-dan-osc'], ['14-previews', 'on-air-pane', 'panel-tayang']]],
  [['Jika ada masalah', 'When you need help'], [
    ['15-problems', 'problems', 'masalah', 'safety'], ['16-help', 'help-and-emergency', 'bantuan-dan-darurat'], ['17-keys', 'keyboard-shortcuts', 'tombol']]]
]
// What a page is about, for search results and the index, where its first sentences are already steps.
const about = {
  '25-midi-osc': ['Ganti slide dengan pedal, pad, atau keyboard MIDI, atau dengan pesan OSC dari QLab, TouchOSC, dan program lain di jaringan.', 'Change slides with a MIDI pedal, pad or keyboard, or with OSC messages from QLab, TouchOSC and other programs on the network.'],
  '24-camera': ['Tampilkan kamera, alat capture HDMI, atau sumber NDI di belakang lirik, dan ketahui apa yang tampil jika gambarnya berhenti.', 'Show a camera, an HDMI capture device or an NDI source behind the lyrics, and know what the screens show when its picture stops.'],
  '21-install': ['Pasang myPresenter di Windows 10, Windows 11, atau macOS 13 ke atas, sambungkan proyektor, berlatih sebelum ibadah, dan perbarui aplikasinya.', 'Install myPresenter on Windows 10, Windows 11 or macOS 13 and later, connect a projector, practise before a service, and update the app.'],
  '23-bring-songs': ['Pindahkan lagu dari OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics, atau ChordPro, dan tambahkan terjemahan Alkitab dari berkas.', 'Move your songs from OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics or ChordPro, and add a Bible translation from a file.'],
  '00-how-it-works': ['Pengertian acara, segmen, kartu, dan slide, dan cara myPresenter menayangkannya di layar jemaat, panggung, dan siaran.', 'What events, segments, cards and slides are, and how myPresenter shows them on the audience, stage and broadcast screens.'],
  '09-plan': ['Susun rundown ibadah: buat dari template, lalu tambah lagu, ayat, PowerPoint, PDF, Canva, gambar, dan video, dan ubah urutannya.', 'Make a rundown from a template, then add songs, Bible verses, PowerPoint, PDF, Canva, pictures and video, and change their order.'],
  '13-paste-lyrics': ['Tempel lirik, dan myPresenter membaginya menjadi bait, reff, dan slide.', 'Paste the lyrics, and myPresenter divides them into verses, choruses and slides.'],
  '11-edit': ['Perbaiki lirik, ubah urutan bagian lagu, dan lihat slidenya sebelum tayang.', 'Correct the lyrics, change the order of the parts and see the slides before they go on air.'],
  '20-loops': ['Atur slide yang berganti sendiri, hitung mundur sebelum ibadah, dan musik di antara kartu, juga dari YouTube.', 'Make slides that change by themselves, a countdown before the service, and music across cards, also from YouTube.'],
  '03-clearing': ['Kosongkan slide, latar, atau semua lapisan dengan F1 sampai F6, atau sembunyikan satu layar saja.', 'Clear the slide, the background or all layers with F1 to F6, or hide only one screen.'],
  '08-bible': ['Cari ayat dengan Ctrl+K menurut referensi atau kata-katanya, tayangkan, ganti terjemahan, dan bagi menjadi beberapa slide.', 'Find a verse with Ctrl+K by its reference or its words, show it, change the translation and split it into slides.'],
  '05-messages': ['Kirim pesan singkat ke layar panggung. Jemaat tidak melihatnya.', 'Send a short message to the stage screen. The congregation does not see it.'],
  '07-audio': ['Pilih output suara, pasang musik pada segmen, periksa suaranya di Live, dan hentikan musik.', 'Choose the audio output, set the music of a segment, check the sound in Live and stop the music.'],
  '14-previews': ['Lihat gambar di layar jemaat, siaran, dan panggung, dan sembunyikan salah satunya.', 'See the picture on the audience, broadcast and stage screens, and hide one of them.'],
  '15-problems': ['Langkah saat core tidak menjawab, layar tidak tersambung, atau jemaat tidak mendengar suara.', 'What to do when the core does not answer, a screen is not connected, or people hear no sound.'],
  '16-help': ['Buka langkah darurat, jalankan perbaikan, dan ajukan pertanyaan di aplikasi booth.', 'Open the emergency steps, run a fix, and ask a question in the booth app.'],
  '17-keys': ['Daftar tombol keyboard untuk slide berikutnya, mengosongkan layar, pesan, dan pencarian.', 'The keyboard shortcuts for the next slide, clearing the screens, messages and search.']
}
const order = topics.flatMap(([, rows]) => rows)
const path = (row, lang) => guideHome[lang] + row[lang === 'id' ? 2 : 1] + '/'

const missing = readdirSync(new URL('en/', folder)).map(f => f.replace('.md', '')).filter(f => !order.some(([file]) => file === f))
if (missing.length) throw new Error(`Give these guide pages an address in marketing/guide-page.mjs: ${missing}`)

const anchor = s => s.toLowerCase().normalize('NFKD').replace(/[^\p{L}\p{N} -]/gu, '').trim().replace(/ +/g, '-')
const plain = s => s.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1').replace(/\*\*/g, '')

function inline(text, lang) {
  return attr(text).replace(/&quot;/g, '"').replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>').replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_, name, to) => {
    const [, file, hash = ''] = to.match(/^(.+?)\.md(#.*)?$/) ?? []
    const row = order.find(([f]) => f === file)
    if (!row && !/^https:/.test(to)) throw new Error(`The guide links to ${to}, which has no page`)
    return `<a href="${row ? path(row, lang) + hash : to}">${name}</a>`
  })
}

// The guide uses headings, paragraphs and lists of one level. Anything else stops the build.
function html(blocks, lang) {
  return blocks.map(block => {
    const rows = block.split('\n'), head = rows[0].match(/^(##+) (.+)$/)
    if (head) return `<h${head[1].length} id="${anchor(plain(head[2]))}">${inline(head[2], lang)}</h${head[1].length}>` + (rows.length > 1 ? html([rows.slice(1).join('\n')], lang) : '')
    const mark = /^- /.test(rows[0]) ? ['ul', /^- /] : /^\d+\. /.test(rows[0]) ? ['ol', /^\d+\. /] : null
    if (!mark) {
      const list = rows.findIndex(r => /^(- |\d+\. )/.test(r))
      if (list > 0) return html([rows.slice(0, list).join('\n'), rows.slice(list).join('\n')], lang)
      if (/^(\||```|>|#)/.test(rows[0])) throw new Error(`The guide has Markdown that this page cannot show: ${rows[0]}`)
      return `<p>${inline(rows.join(' '), lang)}</p>`
    }
    const items = rows.reduce((all, r) => (mark[1].test(r) ? all.push(r.replace(mark[1], '')) : all.push(all.pop() + ' ' + r.trim()), all), [])
    return `<${mark[0]}>${items.map(i => `<li>${inline(i, lang)}</li>`).join('')}</${mark[0]}>`
  }).join('\n')
}

function read(row, lang) {
  const [title, ...blocks] = readFileSync(new URL(`${lang}/${row[0]}.md`, folder), 'utf8').trim().split(/\n{2,}/)
  const words = plain(blocks.filter(b => !b.startsWith('#')).map(b => b.replace(/^(- |\d+\. )/gm, '').replace(/\n/g, ' ')).join(' '))
  // Whole sentences, up to the length that a search result shows.
  const summary = words.match(/[^.!?]+[.!?]+/g).reduce((s, next) => s && (s + next).length > 155 ? s + '\u0000' : s.includes('\u0000') ? s : s + next, '').replace(/\u0000.*/s, '').trim()
  const own = about[row[0]]?.[lang === 'id' ? 0 : 1]
  return { title: title.replace(/^# /, ''), blocks, summary: own ?? summary, first: own ?? words.match(/[^.!?]+[.!?]+/)[0].trim() }
}

export function guidePages(site) {
  const { lang, origin } = site, t = (id, en) => lang === 'id' ? id : en, pick = pair => pair[lang === 'id' ? 0 : 1]
  const texts = new Map(order.map(row => [row, read(row, lang)])), home = t('Panduan', 'Guide')
  const pages = order.map((row, i) => {
    const { title, blocks, summary } = texts.get(row), paths = { id: path(row, 'id'), en: path(row, 'en') }
    const turn = (to, kind, label) => to ? `<a class="${kind}" rel="${kind}" href="${path(to, lang)}"><small>${label}</small>${attr(texts.get(to).title)}</a>` : ''
    const shot = row[3] && `/assets/features/${row[3]}-${lang}.webp`
    return { source: `docs/guide/${lang}/${row[0]}.md`, path: paths[lang], title, summary, html: frame({ ...site, paths, title, description: summary, trail: [[home, guideHome[lang]]],
      schema: [{ '@type': 'TechArticle', headline: title, description: summary, inLanguage: lang, url: origin + paths[lang], about: { '@id': origin + '/#app' }, publisher: { '@id': origin + '/#gkbj' } }],
      body: crumbs => `  <div class="opening wrap"><nav class="crumbs" aria-label="${t('Lokasi halaman', 'Breadcrumb')}">${crumbs}</nav>
    <h1>${attr(title)}</h1></div>
  <div class="reading wrap">
    <nav class="contents" aria-label="${t('Semua halaman panduan', 'All guide pages')}">${topics.map(([name, rows]) => `<b>${pick(name)}</b><ul>${rows.map(r => `<li><a href="${path(r, lang)}"${r === row ? ' aria-current="page"' : ''}>${attr(texts.get(r).title)}</a></li>`).join('')}</ul>`).join('')}</nav>
    <article>${upcoming(row[0], site.version) ? `
      <p class="soon">${t('Bagian ini tersedia di versi berikutnya.', 'This comes with the next version of myPresenter.')}</p>` : ''}
${html(blocks.slice(0, 1), lang)}
${shot ? `<a class="picture" href="${shot}" target="_blank" rel="noopener"><img src="${shot}" width="1920" height="${row[3] === 'safety' ? 933 : 1147}" alt="${attr(title)}" decoding="async"><span>${icon('zoom')}<span class="sr">${t('Buka ukuran asli', 'Open full size')}</span></span></a>` : ''}
${html(blocks.slice(1), lang)}
      <div class="turn">${turn(order[i - 1], 'prev', t('Sebelumnya', 'Previous'))}${turn(order[i + 1], 'next', t('Berikutnya', 'Next'))}</div>
      <p class="report">${t('Ada yang salah atau kurang jelas?', 'Is something wrong or not clear?')} <a href="${repository}/edit/main/docs/guide/${lang}/${row[0]}.md">${t('Perbaiki halaman ini di GitHub', 'Change this page on GitHub')}</a> ${t('atau', 'or')} <a href="${repository}/issues/new/choose">${t('beri tahu kami', 'tell us')}</a>.</p>
    </article>
  </div>` }) }
  })
  const title = t('Panduan myPresenter', 'myPresenter guide')
  const description = t('Cara memasang myPresenter, menyiapkan rundown, menayangkan lirik dan ayat, mengirim lirik ke OBS atau vMix, dan mengatasi masalah saat ibadah.',
    'How to install myPresenter, prepare a rundown, show lyrics and Bible verses, send lyrics to OBS or vMix, and solve a problem during a service.')
  const index = { source: 'marketing/guide-page.mjs', path: guideHome[lang], title, summary: description, html: frame({ ...site, paths: guideHome, title, description,
    body: crumbs => `  <div class="opening wrap"><nav class="crumbs" aria-label="${t('Lokasi halaman', 'Breadcrumb')}">${crumbs}</nav>
    <h1>${title}</h1><p class="lead">${description}</p></div>
  <div class="topics wrap">${topics.map(([name, rows]) => `<section><h2>${pick(name)}</h2><ul>${rows.map(r => `<li><a href="${path(r, lang)}"><b>${attr(texts.get(r).title)}</b><span>${attr(texts.get(r).first)}</span></a></li>`).join('')}</ul></section>`).join('\n    ')}</div>` }) }
  return [index, ...pages]
}
