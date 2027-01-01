// The frame of every page: head, header, footer and the shared styles.
import { readFileSync } from 'node:fs'
import { app, apps, comparePages, demo, downloadPages, featurePages, guideHome, homes, missionPages, own, plan, privacyPages, remote, remotePages, repository } from './addresses.mjs'
import { icon } from './icons.mjs'
import { language, languages, translate } from './languages.mjs'
import { origin, preview } from './preview.mjs'

export const attr = s => s.replace(/&(?!\w+;|#)/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;')
export const style = name => readFileSync(new URL('./' + name, import.meta.url), 'utf8')
const base = style('page.css')
const wordmark = readFileSync(new URL('./assets/mypresenter.svg', import.meta.url), 'utf8').replaceAll('#f2f2f2', 'currentColor').replace('<svg ', '<svg width="152" height="26.5" aria-hidden="true" ')

// Chinese has no spaces, so a browser breaks a heading between any two characters. This lets it break only between words.
const segments = new Intl.Segmenter('zh', { granularity: 'word' })
const wholeWords = html => html.replace(/(<(h[123]|dt|summary)\b[^>]*>)([^]*?)(<\/\2>)/g, (_, open, name, inner, close) => open + inner.split(/(<[^>]+>|&#?\w+;)/).map((part, i) => {
  if (i % 2) return part
  let before = false
  return [...segments.segment(part)].map(({ segment, isWordLike }) => { const gap = before && isWordLike ? '<wbr>' : ''; before = isWordLike; return gap + segment }).join('')
}).join('') + close)

// `paths` is the address of this page in each language, `css` and `script` are its own, `top` is what stands under the header.
export function page({ lang, download, paths, title, heading = title, description, css = '', script, preload = [], schema = [], picture, alt, type, main }) {
  const t = translate(lang), here = paths[lang]
  if (lang.startsWith('zh')) main = wholeWords(main)
  // Another language opens this page in it, or its home page while this page is not there yet.
  const others = languages.map(({ code, name }) => `<a href="${own(paths, code) ? paths[code] : homes[code]}" lang="${code}" hreflang="${code}"${code === lang ? ' aria-current="true"' : own(paths, code) ? ' data-same' : ''}>${name}</a>`)
  const english = to => own(to, lang) ? '' : ` hreflang="en"`, note = to => own(to, lang) ? '' : ` <small>${t('', '(in English)')}</small>`
  const nav = [[featurePages, t('Fitur', 'Features')], [guideHome, t('Panduan', 'Guide')], [comparePages, t('Perbandingan', 'Compare')]]
  const at = to => here === to[lang] ? ' aria-current="page"' : here.startsWith(to[lang]) ? ' aria-current="true"' : ''
  const list = (name, rows) => `<div><h2>${name}</h2><ul>${rows.filter(Boolean).map(([to, text, more = '']) => `<li><a href="${to}"${more}>${text}</a></li>`).join('')}</ul></div>`
  return `<!doctype html>
<html lang="${lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${attr(title)}</title>
  <meta name="description" content="${attr(description)}">
  <meta name="theme-color" content="#f5f6f8" media="(prefers-color-scheme:light)">
  <meta name="theme-color" content="#111317" media="(prefers-color-scheme:dark)">
  <link rel="canonical" href="${origin}${here}">
  ${[...languages.filter(l => own(paths, l.code)).map(l => [l.hreflang, l.code]), ['x-default', 'en']].map(([name, code]) => `<link rel="alternate" hreflang="${name}" href="${origin}${paths[code]}">`).join('\n  ')}
  <link rel="icon" type="image/svg+xml" href="/assets/icon.svg">
  <link rel="apple-touch-icon" href="/assets/icon-256.png">
  ${preview({ lang, path: here, title: heading, description, ...(picture && { picture }), ...(alt && { alt }), ...(type && { type }) })}
  <link rel="preload" href="/assets/host-grotesk.woff2" as="font" type="font/woff2" crossorigin>
  ${preload.map(src => `<link rel="preload" href="${src}" as="image" fetchpriority="high">`).join('')}
  <style>${base}${css}</style>
  <noscript><style>[hidden="until-found"]{content-visibility:visible!important;display:block!important}.js-only{display:none!important}</style></noscript>
  ${script ? `<script src="/assets/${script}" defer></script>` : ''}
  ${schema.length ? `<script type="application/ld+json">${JSON.stringify({ '@context': 'https://schema.org', '@graph': schema }).replace(/</g, '\\u003c')}</script>` : ''}
</head>
<body>
<a class="skip" href="#main">${t('Langsung ke isi', 'Skip to content')}</a>
<header class="top wrap">
  <a class="brand" href="${homes[lang]}" aria-label="myPresenter · ${t('Beranda', 'Home')}">${wordmark}</a>
  <nav aria-label="${t('Halaman', 'Pages')}">${nav.map(([to, name]) => `<a href="${to[lang]}"${english(to)}${at(to)}>${name}</a>`).join('')}</nav>
  <button type="button" class="language" popovertarget="languages" aria-label="${t('Bahasa', 'Language')}: ${language(lang).name}">${icon('globe')}</button>
  <nav class="languages" id="languages" popover aria-label="${t('Bahasa', 'Language')}">${others.join('')}</nav>
  ${download && here !== download ? `<a class="button small" href="${download}">${t('Unduh', 'Download')}</a>` : ''}
</header>
<main id="main">
${main}
</main>
<footer><div class="wrap">
  ${list('myPresenter', [download && [download, t('Unduh', 'Download')], [featurePages[lang], t('Semua fitur', 'All features') + note(featurePages), english(featurePages)], [comparePages[lang], t('Bandingkan dengan aplikasi lain', 'Compare with other apps')], [demo, t('Coba di browser', 'Try it in the browser')]])}
  ${list(t('Bantuan', 'Help'), [[guideHome[lang], t('Panduan', 'Guide') + note(guideHome), english(guideHome)], [remotePages[lang], t('Bantuan dan privasi Remote', 'Remote help and privacy')], [privacyPages[lang], t('Kebijakan privasi', 'Privacy policy') + note(privacyPages), english(privacyPages)], [repository + '/issues/new/choose', t('Laporkan masalah', 'Report a problem')], ['mailto:gkbj@rlvnt.id', 'gkbj@rlvnt.id']])}
  ${list(t('Proyek', 'The project'), [[repository, t('Kode sumber di GitHub', 'Source code on GitHub')], [plan, 'myPlan'], [remote, 'myPresenter Remote'], [missionPages[lang], t('Misi digital GKBJ', 'GKBJ digital mission') + note(missionPages), english(missionPages)]])}
  <nav class="tongues" aria-label="${t('Bahasa', 'Language')}">${others.join('')}</nav>
  <p>© 2026 GKBJ Taman Kencana, Jakarta. <a href="https://ndi.video/">NDI®</a> ${t('adalah merek dagang terdaftar milik Vizrt NDI AB.', 'is a registered trademark of Vizrt NDI AB.')}</p>
</div></footer>
</body>
</html>
`
}

// The way back of a page below the home page, as links and for search engines.
export function trail(lang, title, path, steps = []) {
  const all = [['myPresenter', homes[lang]], ...steps]
  return {
    links: `<nav class="crumbs" aria-label="${translate(lang)('Lokasi halaman', 'Breadcrumb')}">${all.map(([name, to]) => `<a href="${to}">${name}</a>`).join('<span aria-hidden="true">/</span>')}</nav>`,
    schema: { '@type': 'BreadcrumbList', itemListElement: [...all, [title, path]].map(([name, to], i) => ({ '@type': 'ListItem', position: i + 1, name, item: origin + to })) }
  }
}

// A picture of the app that opens in its full size. A phone shows only one part of these: [place in the width in percent, ratio].
const parts = { prepare: [38], live: [38], bible: [40], backgrounds: [39], speakers: [92], songs: [100, 4 / 3], ready: [79, 1.1], safety: [11, 4 / 3] }
export const shot = (lang, src, height, alt, { width = 1920, eager = false, plain = false, part: [at, ratio = 1] = parts[src.match(/(\w+)-\w+\.webp$/)?.[1]] ?? [] } = {}) => `<a class="picture${plain ? ' plain' : ''}${at === undefined ? '' : ' part'}"${at === undefined ? '' : ` style="--at:${at}%;--ratio:${ratio}"`} href="${src}" target="_blank" rel="noopener"><img src="${src}" width="${width}" height="${height}"${eager ? '' : ' loading="lazy"'} decoding="async" alt="${attr(alt)}"><span>${icon('zoom')}<span>${translate(lang)('Lihat gambar penuh', 'See the full picture')}</span></span></a>`

// One app in the browser and in both stores, in the same order on every page. The first button names the address,
// because people also type it on another phone.
export function ways(lang, name) {
  const t = translate(lang), { web, android, ios } = apps.find(a => a.name === name)
  const way = (href, picture, text, quiet) => href ? `<li><a class="button ${quiet ? 'quiet' : 'soft'}" href="${href}">${icon(picture)} ${text}</a></li>` : ''
  return `<ul class="ways" aria-label="${t('Buka atau pasang {app}', 'Open or install {app}').replace('{app}', name)}">${way(web, 'globe', `${t('Buka', 'Open')} ${new URL(web).host}`)}${way(android, 'googleplay', 'Google Play', true)}${way(ios, 'apple', 'App Store', true)}</ul>`
}

// The way to the desktop app: both systems on one button, or the browser while there is no release.
export function get(lang, download) {
  const t = translate(lang), free = t('Unduh gratis', 'Free download'), open = t('Buka di browser', 'Open in the browser')
  return download ? `<a class="button" href="${download}">${icon('windows')}${icon('apple')} ${free}</a>` : `<a class="button" href="${app}">${icon('launch')} ${open}</a>`
}
