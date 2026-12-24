// The frame of the pages to read: the guide and the comparison.
import { readFileSync } from 'node:fs'
import { icon } from './icons.mjs'
import { comparePages, featurePages, guideHome, repository } from './features-page.mjs'

const css = ['features.css', 'reading.css'].map(name => readFileSync(new URL('./' + name, import.meta.url), 'utf8')).join('\n')
export const attr = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;')

// `trail` is the way back: [name, path] of each page above this one. `paths` holds this page's address in both languages.
export function frame({ lang, pages, origin, brand, download, paths, title, description, picture, trail = [], schema = [], body }) {
  const t = (id, en) => lang === 'id' ? id : en, other = t('en', 'id'), url = origin + paths[lang]
  const steps = [['myPresenter', pages[lang][0]], ...trail]
  const graph = [{ '@type': 'BreadcrumbList', itemListElement: [...steps, [title, paths[lang]]].map(([name, path], i) => ({ '@type': 'ListItem', position: i + 1, name, item: origin + path })) }, ...schema]
  return `<!doctype html>
<html lang="${lang}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${attr(title)} | myPresenter</title>
  <meta name="description" content="${attr(description)}">
  <meta name="theme-color" content="#08090d">
  <link rel="canonical" href="${url}">
  ${['id', 'en', 'x-default'].map(code => `<link rel="alternate" hreflang="${code}" href="${origin}${paths[code === 'id' ? 'id' : 'en']}">`).join('\n  ')}
  <link rel="icon" type="image/svg+xml" href="/assets/icon.svg">
  <link rel="apple-touch-icon" href="/assets/icon-256.png">
  <meta property="og:type" content="article">
  <meta property="og:site_name" content="myPresenter">
  <meta property="og:url" content="${url}">
  <meta property="og:title" content="${attr(title)}">
  <meta property="og:description" content="${attr(description)}">
  <meta property="og:image" content="${origin}${picture ?? `/assets/social-${lang}.jpg`}">
  <meta name="twitter:card" content="summary_large_image">
  <link rel="preload" href="/assets/inter.woff2" as="font" type="font/woff2" crossorigin>
  <style>${css}</style>
  <script type="application/ld+json">${JSON.stringify({ '@context': 'https://schema.org', '@graph': graph }).replace(/</g, '\\u003c')}</script>
</head>
<body>
<a class="skip" href="#main">${t('Langsung ke isi', 'Skip to content')}</a>
<header class="top wrap">
  <a class="brand" href="${pages[lang][0]}" aria-label="myPresenter · ${t('Beranda', 'Home')}">${brand}</a>
  <a class="plain" href="${repository}">GitHub</a>
  <a class="plain" lang="${other}" hreflang="${other}" href="${paths[other]}">${icon('globe')} ${t('English', 'Indonesia')}</a>
  ${download ? `<a class="button primary" href="${download}">${icon('download')} ${t('Unduh gratis', 'Free download')}</a>` : ''}
</header>
<main id="main">
${body(steps.map(([name, path]) => `<a href="${path}">${name}</a><span aria-hidden="true">/</span>`).join(''))}
</main>
<footer class="wrap"><a href="${pages[lang][0]}">${t('Beranda', 'Home')}</a><a href="${featurePages[lang]}">${t('Semua fitur', 'All features')}</a><a href="${guideHome[lang]}">${t('Panduan', 'Guide')}</a><a href="${comparePages[lang]}">${t('Perbandingan', 'Compare')}</a>${download ? `<a href="${download}">${t('Unduh', 'Download')}</a>` : ''}<a href="${repository}">GitHub</a>
  <small>© 2026 GKBJ</small><small lang="en"><a href="https://ndi.video/">NDI®</a> is a registered trademark of Vizrt NDI AB.</small></footer>
</body>
</html>
`
}
