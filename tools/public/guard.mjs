// Stops a push that would publish something private. The pre-push hook runs it.
//   node tools/public/guard.mjs [commit] [commit the public repository already has]
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { execFileSync, spawnSync } from 'node:child_process'
import { email, emailOk, privateFile, secrets } from './files.mjs'

const root = path.join(import.meta.dirname, '../..'), [ref = 'HEAD', known] = process.argv.slice(2)
const git = (...a) => execFileSync('git', ['-C', root, ...a], { encoding: 'utf8', maxBuffer: 1 << 28 }).trim()
const bad = [], range = known ? [`${known}..${ref}`] : [ref]

// Every new commit, not only the last: a file that was added and then removed is published too.
for (const commit of git('rev-list', ...range).split('\n').filter(Boolean)) {
  const short = commit.slice(0, 8), [who, message] = git('show', '-s', '--format=%an %ae %cn %ce%x00%B', commit).split('\0')
  for (const s of secrets) if (who.includes(s) || message.includes(s)) bad.push(`${short}: the author or the message contains ${s}`)
  if (/\broot@|@localhost\b/.test(who)) bad.push(`${short}: the author is this computer; set user.name and user.email as in the main checkout`)
  for (const f of git('diff-tree', '--root', '-r', '-m', '--no-commit-id', '--name-only', '--diff-filter=d', commit).split('\n').filter(Boolean)) {
    if (privateFile(f)) { bad.push(`${short}: ${f} is private`); continue }
    const data = execFileSync('git', ['-C', root, 'cat-file', 'blob', `${commit}:${f}`], { maxBuffer: 1 << 28 })
    if (data.length > 40e6) bad.push(`${short}: ${f} has ${Math.round(data.length / 1e6)} MB`)
    for (const s of secrets) if (data.includes(s)) bad.push(`${short}: ${f} contains ${s}`)
    if (!data.includes(0)) for (const [a] of data.toString('utf8').matchAll(email)) if (!emailOk(f, a)) bad.push(`${short}: ${f} has the e-mail address ${a}`)
  }
}

const out = fs.mkdtempSync(path.join(os.tmpdir(), 'mp-public-'))
try {
  execFileSync('bash', ['-c', 'set -o pipefail; git -C "$1" archive "$2" | tar -x -C "$3"', '-', root, ref, out])
  for (const f of git('ls-tree', '-r', '--name-only', ref).split('\n').filter(f => f.endsWith('.md')))
    for (const [, link] of fs.readFileSync(path.join(out, f), 'utf8').matchAll(/(?:\]\(|(?:src|srcset|href)=")(?!https?:|mailto:|#)([^)"#\s]+)/g))
      if (!fs.existsSync(path.join(out, path.dirname(f), decodeURI(link)))) bad.push(`${f}: link to ${link}, which is not public`)
  for (const [cmd, a] of [['gitleaks', ['dir', out, '--config', path.join(root, 'tools/public/gitleaks.toml'), '--no-banner', '--no-color', '--redact', '-v']],
    ['node', [path.join(root, 'tools/public/english.mjs'), out]]]) if (spawnSync(cmd, a, { stdio: 'inherit' }).status) bad.push(`${cmd} found something, see above`)
} finally { fs.rmSync(out, { recursive: true }) }
if (bad.length) { console.error([...new Set(bad)].slice(0, 40).join('\n')); process.exit(1) }
console.log(`${ref}: nothing private`)
