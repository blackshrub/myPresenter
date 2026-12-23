// Proves that every feature of the inventory is on both feature pages, in both languages.
// node marketing/coverage.mjs INVENTORY.md [built site, default marketing/dist]
// INVENTORY.md lists features as "- **Name** — text" under "## Group" headings, before "## Engineering facts".
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { chapters, featureCount, notClaimed } from './features.mjs'

const [inventory, site = fileURLToPath(new URL('./dist', import.meta.url))] = process.argv.slice(2)
const plain = s => s.replaceAll('’', "'").trim()
const wanted = readFileSync(inventory, 'utf8').split('\n## Engineering facts')[0]
  .split('\n').map(line => /^- \*\*(.+?)\*\*/.exec(line)?.[1]).filter(Boolean).map(plain)
const rows = chapters.flatMap(c => c.sections.flatMap(([, list]) => list.map(row => [c.id, ...row])))
const known = new Map(rows.map(row => [plain(row[1]), row]))
const skipped = new Set(Object.keys(notClaimed).map(plain))
const problems = []

if (known.size !== rows.length) problems.push('A feature is listed twice')
for (const name of wanted) if (!known.has(name) && !skipped.has(name)) problems.push('Missing: ' + name)
for (const name of skipped) if (known.has(name)) problems.push('Listed, but marked as not claimed: ' + name)
const extra = [...known.keys()].filter(name => !wanted.includes(name))

// Visible text of a page section, as a reader gets it.
const read = html => html.replace(/<(script|style)[\s\S]*?<\/\1>/g, '').replace(/<[^>]+>/g, ' ')
  .replaceAll('&amp;', '&').replaceAll('&#39;', "'").replaceAll('&quot;', '"').replace(/\s+/g, ' ')
for (const [lang, path, name] of [['id', 'fitur', 2], ['en', 'en/features', 4]]) {
  const html = readFileSync(join(site, path, 'index.html'), 'utf8')
  const parts = Object.fromEntries(chapters.map((c, i) => {
    const from = html.indexOf(`id="${c.id}"`), next = chapters[i + 1]
    const to = next ? html.indexOf(`id="${next.id}"`) : html.length
    if (from < 0 || to < from) problems.push(`${lang}: no chapter ${c.id}`)
    return [c.id, read(html.slice(from, to))]
  }))
  let found = 0
  for (const row of rows) {
    if (parts[row[0]].includes(row[name]) && parts[row[0]].includes(row[name + 1])) found++
    else problems.push(`${lang}: "${row[1]}" is not in chapter ${row[0]}`)
  }
  console.log(`${path}: ${found} of ${rows.length} features, name and text, in their chapter`)
}
console.log(`inventory: ${wanted.length} features, ${wanted.length - skipped.size} may be claimed, ${featureCount} on each page`)
if (extra.length) console.log('new since the inventory: ' + extra.join(', '))
for (const [name, why] of Object.entries(notClaimed)) console.log(`not claimed: ${name} (${why})`)
if (problems.length) { console.error(problems.join('\n')); process.exit(1) }
