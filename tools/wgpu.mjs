// Is our wgpu the newest one, and do the libraries in third_party/ follow it by now? Asks crates.io.
// Without network it says so and passes: a push must not wait for another site.
import { existsSync, readFileSync } from 'node:fs';

const text = (file) => readFileSync(new URL(`../${file}`, import.meta.url), 'utf8');
const ask = async (path) => {
  const answer = await fetch(`https://crates.io/api/v1/crates/${path}`, {
    headers: { 'user-agent': 'dependency-version-check' }, signal: AbortSignal.timeout(8000),
  });
  if (!answer.ok) throw new Error(`crates.io answers ${answer.status}`);
  return answer.json();
};
const major = (version) => version.split('.')[0].replace(/\D/g, '');

try {
  const newest = (await ask('wgpu')).crate.max_stable_version;
  const ours = text('core/Cargo.lock').match(/name = "wgpu"\nversion = "([^"]+)"/)[1];
  if (ours !== newest) {
    console.error(`wgpu ${newest} is out and we use ${ours}. Update it before other work: read its changelog, run the renderer tests and compare the frame times.`);
    process.exitCode = 1;
  } else console.log(`wgpu ${ours} is the newest`);
  for (const name of ['gpu-video', 'vmx']) {
    if (!existsSync(new URL(`../third_party/${name}`, import.meta.url))) continue;
    const version = (await ask(name)).crate.max_stable_version;
    const wants = (await ask(`${name}/${version}/dependencies`)).dependencies.find((d) => d.crate_id === 'wgpu');
    if (wants && major(wants.req) === major(newest)) console.log(`${name} ${version} uses wgpu ${newest}: remove third_party/${name}`);
  }
} catch (error) {
  console.log(`wgpu version not checked: ${error.message}`);
}
