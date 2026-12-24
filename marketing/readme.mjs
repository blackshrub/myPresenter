// Writes what the README shows from the site's own data, in English:
//   node marketing/readme.mjs     docs/readme/charts/*.svg and docs/FEATURES.md
import fs from 'node:fs'
import path from 'node:path'
import { architecture } from './architecture.mjs'
import { charts, svg, themes } from './charts.mjs'
import { chapters, featureCount } from './features.mjs'
import { upcoming } from './upcoming.mjs'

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
