// Writes what the README shows from the site's own data, in English:
//   node marketing/readme.mjs     docs/readme/charts/*.svg, docs/FEATURES.md and the download buttons
// It prints the buttons for the text of the GitHub release.
import fs from 'node:fs'
import path from 'node:path'
import { architecture } from './architecture.mjs'
import { charts, svg, themes } from './charts.mjs'
import { chapters, featureCount } from './features.mjs'
import { icon } from './icons.mjs'
import { released, upcoming } from './upcoming.mjs'

const docs = path.join(import.meta.dirname, '../docs'), out = path.join(docs, 'readme/charts')
fs.mkdirSync(out, { recursive: true })
for (const theme in themes) {
  fs.writeFileSync(path.join(out, `architecture-${theme}.svg`), architecture('en', theme))
  for (const name in charts) fs.writeFileSync(path.join(out, `${name}-${theme}.svg`), svg(name, 'en', theme))
}

const lines = ['# Everything myPresenter does', '',
  `${featureCount} features in ${chapters.length} chapters, in the order of the work: prepare, run, stay safe, then the content, the people and the engine. This page is written by \`node marketing/readme.mjs\` from \`marketing/features.mjs\`.`, '',
  chapters.map(c => `[${c.name[1]}](#${c.name[1].toLowerCase().replace(/[^a-z0-9 -]/g, '').replaceAll(' ', '-')})`).join(' · '), '']
for (const c of chapters) {
  lines.push(`## ${c.name[1]}`, '')
  for (const [name, rows] of c.sections) {
    if (c.sections.length > 1) lines.push(`### ${name[1]}`, '')
    lines.push(...rows.map(r => `- **${r[3]}.** ${r[4]}${upcoming(r[0]) ? ' *(In the next version.)*' : ''}`), '')
  }
}
fs.writeFileSync(path.join(docs, 'FEATURES.md'), lines.join('\n'))

// One button for each system, with its own margin, because GitHub allows no spacing. Windows gets the installer of the release page. The Mac package is only on our site.
const systems = [
  ['windows', 'Windows', 'Windows 10 or 11', 'screen', `https://github.com/blackshrub/myPresenter/releases/download/v${released}/myPresenter-${released}-Windows-x64.exe`],
  ['mac', 'Mac', 'macOS 13 or later', 'laptop', `https://mypresenter.gkbj.org/download/myPresenter-${released}-macOS-Universal.pkg`]
]
for (const [file, name, needs, picture] of systems) {
  fs.writeFileSync(path.join(docs, `readme/download-${file}.svg`), `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-6 -6 296 76" width="296" height="76" role="img" aria-label="Download for ${name}, ${needs}" font-family="-apple-system,'Segoe UI','Noto Sans',Helvetica,Arial,sans-serif" fill="#fff"><rect width="284" height="64" rx="12" fill="#4a61b8"/>${
    icon(picture).replace(/<svg[^>]*>/, '<svg x="20" y="17" width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="#fff" color="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">')
  }<text x="66" y="29" font-size="17" font-weight="600">Download for ${name}</text><text x="66" y="48" font-size="13" fill="#e3e8fa">${needs}</text></svg>\n`)
}
const buttons = pictures => '<p align="center">\n' + systems.map(([file, name, needs, , url]) =>
  `  <a href="${url}"><img src="${pictures}docs/readme/download-${file}.svg" alt="Download for ${name}, ${needs}" width="296" height="76"></a>`).join('\n') + '\n</p>'
const readme = path.join(docs, '../README.md'), block = /(<!-- download -->\n)[^]*?(\n<!-- \/download -->)/
fs.writeFileSync(readme, fs.readFileSync(readme, 'utf8').replace(block, (_, start, end) => start + buttons('') + end))
console.log(buttons('https://raw.githubusercontent.com/blackshrub/myPresenter/main/'))
