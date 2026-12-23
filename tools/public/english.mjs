// Finds Indonesian in the comments and documents of the code: node tools/public/english.mjs [folder]
// Texts that Indonesian people read are left out: translations, the Indonesian guide, spelling data, test data, and documents about Indonesian wording.
import fs from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { privateFile } from './files.mjs'

const root = process.argv[2] ?? path.join(import.meta.dirname, '../..')
const exported = process.argv[2] !== undefined
const list = exported
  ? fs.readdirSync(root, { recursive: true, withFileTypes: true }).filter(f => f.isFile() && !f.parentPath.includes('/.git/'))
    .map(f => path.relative(root, path.join(f.parentPath, f.name)))
  : execFileSync('git', ['-C', root, 'ls-files'], { encoding: 'utf8', maxBuffer: 1 << 26 }).split('\n').filter(f => f && !privateFile(f))
const localized = /^(data\/|ui\/lib\/l10n\/|docs\/guide\/(id\/|ste-id)|tools\/demo\/id\/|docs\/text\/|docs\/ui\/copy\.md|tools\/lyricref\/testdata\/)|\.g\.dart$/
const text = /\.(rs|dart|ts|tsx|js|mjs|cjs|py|sh|ps1|glsl|wgsl|proto|swift|kt|kts|java|cc|cpp|h|m|mm|css|html|toml|ya?ml|md|txt|cmake|plist|xml)$|(^|\/)(NOTICE|Dockerfile|run)$/
const words = new Set(('yang dan untuk dengan dari tidak adalah pada oleh atau sudah belum bisa harus agar akan juga setiap saat tanpa ' +
  'karena jika sebelum sesudah hanya lebih ini itu ada').split(' '))
const comment = /^\s*(?:\/\/[/!]?|#|\*|<!--|--)\s?(.*)|\s\/\/\s(.*)$/

let found = 0
for (const file of list) {
  if (localized.test(file) || !text.test(file)) continue
  const whole = /\.(md|txt)$/.test(file)
  fs.readFileSync(path.join(root, file), 'utf8').split('\n').forEach((line, i) => {
    const m = comment.exec(line)
    const said = (whole ? line : m?.[1] ?? m?.[2] ?? '').replace(/(["'`“‘]).*?["'`”’]/g, '')
    const all = said.toLowerCase().match(/[a-z]+/g) ?? [], hits = all.filter(w => words.has(w)).length
    if (hits >= 2 && hits / all.length > 0.12) { found++; console.log(`${file}:${i + 1}: ${line.trim().slice(0, 120)}`) }
  })
}
console.log(found ? `${found} lines read as Indonesian` : 'comments and documents are in English')
process.exit(found ? 1 : 0)
