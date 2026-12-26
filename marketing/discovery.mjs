// The files that tell search engines and assistants what is here: robots.txt, sitemap.xml, llms.txt and the IndexNow key.
import { execFileSync } from 'node:child_process'
import { writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { featurePages, repository } from './features-page.mjs'
import { since } from './upcoming.mjs'

const root = resolve(import.meta.dirname, '..')
// Bing and the engines that share its index accept new addresses from the site that serves this key. It is public by design.
export const indexNowKey = '7c1f0a5de94b4f2f8b6d3f0c9a27e415'

// The day of the last commit that changed a source of the page. Without git the sitemap leaves the day out.
function changed(files) {
  try { return execFileSync('git', ['log', '-1', '--format=%cs', '--', ...files], { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim() } catch { return '' }
}

// `pages`: { path, sources, title, summary } of every address in the sitemap. llms.txt lists the English ones that have a title.
export function announce(out, origin, pages, version) {
  const days = new Map(), day = sources => { const key = sources.join(); if (!days.has(key)) days.set(key, changed(sources)); return days.get(key) }
  writeFileSync(join(out, 'robots.txt'), `User-agent: *\nAllow: /\nSitemap: ${origin}/sitemap.xml\n`)
  writeFileSync(join(out, 'sitemap.xml'), `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${pages.map(({ path, sources }) => `  <url><loc>${origin}${path}</loc>${day(sources) && `<lastmod>${day(sources)}</lastmod>`}</url>`).join('\n')}
</urlset>
`)
  writeFileSync(join(out, indexNowKey + '.txt'), indexNowKey)
  const row = ({ path, title, summary }) => `- [${title}](${origin}${path}): ${summary}`
  const english = pages.filter(p => p.title && !p.path.startsWith('/id/')), guide = english.filter(p => p.path.startsWith('/guide/'))
  writeFileSync(join(out, 'llms.txt'), `# myPresenter

> Free, open-source church presentation software for Windows and macOS. It shows song lyrics, Bible verses, sermon slides and video on the room, stage and stream screens at the same time, each with its own layout.

- Price: free, without a subscription. Licence: GPL-3.0. Source code: ${repository}
- Systems: Windows 10 or 11 (x64), macOS 13 or later (Apple silicon and Intel). A second operator can work in Chrome or Edge.
- Engine: our own, written in Rust, draws every screen on the GPU through Vulkan, DirectX 12 or Metal. Tests: ${origin}/#performa
- Outputs: displays, NDI with transparency for OBS and vMix, and OMT. ${since('SDI with key and fill', version, 'SDI with key and fill through a Blackmagic card', 'The next version adds SDI with key and fill, MIDI and OSC')}. It has no CCLI report, and it does not stream or record.
- Equipment: a USB camera, an HDMI capture device or an NDI source behind the lyrics. MIDI, OSC and Stream Deck (through Bitfocus Companion) change the slides.
- Imports: ProPresenter 7 libraries, songs of OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics and ChordPro, PowerPoint, PDF and Canva.${since('Single ProPresenter files', version, ' Single ProPresenter files (.pro and .pro6) add their songs to the library.', ' The next version adds single ProPresenter files (.pro and .pro6).')}
- With it: myPlan to prepare the service on a phone or in a browser, and myPresenter Remote for each speaker, on Android, iPhone and in a browser. Speakers move only their own slides, on their turn, over any network.
- Languages of songs: 37, from Afrikaans to Zulu, with Chinese (traditional and simplified), Japanese, Korean, Thai, Hindi and Tamil among them, and a translation under each line.
- Bibles: the King James Version and the Chinese Union Version of 1919 (和合本) in both scripts are included. Others come from OSIS, Zefania, OpenSong, USFM or JSON files. Book names are found in 15 languages.
- Languages of the buttons and the guide: English and Indonesian. Made by GKBJ Taman Kencana, a church in Jakarta.

## Pages

${english.filter(p => !guide.includes(p)).map(row).join('\n')}

## Guide

${guide.map(row).join('\n')}

## Source code

- [README](${repository}/blob/main/README.md): what the app does, measurements and how it is built
- [All features as text](${repository}/blob/main/docs/FEATURES.md)
- [How to contribute](${repository}/blob/main/CONTRIBUTING.md)
`)
}
