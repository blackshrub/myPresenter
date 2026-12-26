// Does a library in one of our lock files have a known vulnerability? Asks osv.dev, which collects the advisories of
// crates.io, npm, PyPI and pub.dev. Without network it says so and passes: a push must not wait for another site.
//   node tools/vulnerabilities.mjs [folder of another checkout]
// Update the library when it says something. When that is not possible yet, vulnerabilities.json says why, with a
// date: after it the finding counts again. research/ and
// tools/store-check are left out: they measured old decisions, and nothing of them is in an app.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

const root = resolve(process.argv[2] ?? new URL('..', import.meta.url).pathname);
const accepted = JSON.parse(readFileSync(new URL('vulnerabilities.json', import.meta.url), 'utf8'));
const today = new Date().toISOString().slice(0, 10);

/** What each kind of lock file calls a package from its public registry: [name, version]. */
const kinds = [
  [/(^|\/)Cargo\.lock$/, 'crates.io', /^name = "([^"]+)"\nversion = "([^"]+)"\nsource = "registry/gm],
  [/(^|\/)pnpm-lock\.yaml$/, 'npm', /^ {2}'?((?:@[^@/\s]+\/)?[^@\s'/(]+)@(\d[^(':\s]*)'?:\s*$/gm],
  [/(^|\/)yarn\.lock$/, 'npm', /^ {2}resolution: "((?:@[^@/\s]+\/)?[^@\s"/]+)@npm:([^":]+)"$/gm],
  [/(^|\/)pubspec\.lock$/, 'Pub', /^ {2}(\w+):\n(?: {4,}.*\n)*? {4}source: hosted\n {4}version: "([^"]+)"/gm],
  [/(^|\/)requirements[^/]*\.txt$/, 'PyPI', /^([\w.-]+)==([\w.]+)/gm],
];
const used = new Map(); // "ecosystem name version" to the lock files that name it
for (const file of execFileSync('git', ['-C', root, 'ls-files'], { encoding: 'utf8', maxBuffer: 1 << 26 }).split('\n')) {
  for (const [name, ecosystem, line] of kinds) {
    if (!name.test(file) || /^(research|tools\/store-check)\//.test(file)) continue;
    const found = [...readFileSync(join(root, file), 'utf8').matchAll(line)];
    if (!found.length) throw new Error(`no package found in ${file}: its format changed`);
    for (const [, library, version] of found) {
      const key = `${ecosystem} ${library} ${version}`;
      used.set(key, (used.get(key) ?? new Set()).add(file));
    }
  }
}

const packages = [...used.keys()];
const known = new Map();
try {
  for (let i = 0; i < packages.length; i += 900) {
    const part = packages.slice(i, i + 900);
    const queries = part.map((key) => {
      const [ecosystem, name, version] = key.split(' ');
      return { package: { ecosystem, name }, version };
    });
    const answer = await fetch('https://api.osv.dev/v1/querybatch', {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ queries }), signal: AbortSignal.timeout(20000),
    });
    if (!answer.ok) throw new Error(`osv.dev answers ${answer.status}`);
    (await answer.json()).results.forEach((r, at) => r.vulns && known.set(part[at], r.vulns.map((v) => v.id)));
  }
} catch (error) {
  console.log(`known vulnerabilities not checked: ${error.message}`);
  process.exit(0);
}

// PyPI reads Pillow and pillow as one name.
const same = (a, b) => a.toLowerCase() === b.toLowerCase();
let open = 0;
for (const [key, ids] of known) {
  const [, name, version] = key.split(' ');
  const because = accepted.find((a) => same(a.package, name) && a.version === version && a.until >= today);
  const left = ids.filter((id) => !because?.ids.includes(id));
  if (!left.length) continue;
  open += 1;
  console.error(`${key}: ${left.slice(0, 3).map((id) => `https://osv.dev/${id}`).join(' ')}${left.length > 3 ? ` and ${left.length - 3} more` : ''}\n  in ${[...used.get(key)].join(', ')}`);
}
for (const a of accepted) {
  if (![...known.keys()].some((key) => same(key.slice(key.indexOf(' ') + 1), `${a.package} ${a.version}`))) console.log(`${a.package} ${a.version} is gone or has no finding: remove it from tools/vulnerabilities.json`);
}
if (open) {
  console.error(`${open} libraries with a known vulnerability. Update them, or say in tools/vulnerabilities.json why that has to wait.`);
  process.exitCode = 1;
} else console.log(`no open vulnerability in ${packages.length} libraries`);
