// Web QA for tools/qa/run: Chrome without a screen drives the shared Web build against a real core.
//   node qa.mjs run [task...]   run the operator tasks in tasks.mjs and check each against its step budget
//   node qa.mjs serve           keep Chrome open for hand steps (DevTools port QA_CDP, default 9333)
//   node qa.mjs drive STEP...   run steps in the Chrome of `serve`
// Steps: open URL | size W H | shot NAME [X Y W H] | click X Y | rclick X Y | dbl X Y | move X Y
//   scroll X Y DY | drag X1 Y1 X2 Y2 | key KEY | type TEXT | clickl LABEL [N] | expect LABEL
//   focus LABEL | wait MS | labels [FILTER] | eval JS
// click, rclick, dbl, drag, key, type and clickl are operator steps. Each one counts against the budget.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const { chromium } = createRequire(path.join(here, '../../apps/myplan/package.json'))('playwright-core');
const env = process.env;
const app = `http://127.0.0.1:${env.QA_PORT ?? 17950}/`;
const cdp = `http://127.0.0.1:${env.QA_CDP ?? 9333}`;
const out = env.QA_OUT ?? path.join(here, '../../target/qa/shots');
const viewport = { width: 1920, height: 1032 };
const args = ['--enable-unsafe-swiftshader', '--hide-scrollbars', '--mute-audio', '--force-device-scale-factor=1'];
const operator = new Set(['click', 'rclick', 'dbl', 'drag', 'key', 'type', 'clickl']);

// The operators' language, and the moment Flutter paints its first frame.
const init = () => {
  localStorage.setItem('myPresenter.language', 'id');
  window.qaFirstFrame = 0;
  window.addEventListener('flutter-first-frame', () => { window.qaFirstFrame = performance.now(); });
};

// Flutter Web shows its controls to the browser only through the semantics tree.
const nodes = (page, filter) => page.evaluate((f) => [...document.querySelectorAll('flt-semantics, [role]')].map((e) => {
  const r = e.getBoundingClientRect();
  const label = (e.getAttribute('aria-label') || (e.querySelector('flt-semantics, [role]') ? '' : e.textContent) || '')
    .replace(/\s+/g, ' ').trim();
  return { role: e.getAttribute('role') || '', label, x: Math.round(r.x + r.width / 2), y: Math.round(r.y + r.height / 2),
    w: Math.round(r.width), h: Math.round(r.height), off: e.getAttribute('aria-disabled') === 'true',
    sel: e.getAttribute('aria-selected') || e.getAttribute('aria-checked') || '' };
}).filter((o) => o.label && o.w > 0 && o.h > 0 && (!f || o.label.toLowerCase().includes(f.toLowerCase()))), filter);

// Waits for the label and for its place to settle: a page that is still sliding in moves its controls.
async function find(page, label, timeout = 10000) {
  let before = '';
  for (const end = Date.now() + timeout; ;) {
    const hits = await nodes(page, label);
    const buttons = hits.filter((o) => o.role === 'button' && !o.off);
    const found = buttons.length ? buttons : hits;
    const place = JSON.stringify(found.map((o) => [o.x, o.y, o.w, o.h]));
    if (found.length && place === before) return found;
    if (Date.now() > end) return found;
    before = place;
    await page.waitForTimeout(120);
  }
}

async function load(page) {
  await page.goto(app, { waitUntil: 'domcontentloaded' });
  await page.waitForFunction(() => window.qaFirstFrame > 0, null, { timeout: 60000, polling: 20 });
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
  // Keys work once the service is open, so every task starts there.
  for (const end = Date.now() + 30000; !(await nodes(page, 'Slide 1 dari')).length; await page.waitForTimeout(20)) {
    if (Date.now() > end) throw new Error('the service slides did not show');
  }
  return page.evaluate(() => [Math.round(window.qaFirstFrame), Math.round(performance.now())]);
}

// Returns the operator steps taken and the longest wait from a step to the result it expects.
async function steps(page, list, log = console.log) {
  const a = [...list];
  const n = () => Number(a.shift());
  let count = 0, last = Date.now(), slowest = 0;
  while (a.length) {
    const c = a.shift();
    if (c === 'open') await page.goto(a.shift(), { waitUntil: 'load' });
    else if (c === 'size') await page.setViewportSize({ width: n(), height: n() });
    else if (c === 'shot') {
      const name = a.shift();
      const clip = /^\d+$/.test(a[0] ?? '') ? { x: n(), y: n(), width: n(), height: n() } : undefined;
      fs.mkdirSync(out, { recursive: true });
      await page.screenshot({ path: path.join(out, `${name}.png`), clip });
      log(`shot ${path.join(out, `${name}.png`)}`);
    } else if (c === 'click') await page.mouse.click(n(), n());
    else if (c === 'rclick') await page.mouse.click(n(), n(), { button: 'right' });
    else if (c === 'dbl') await page.mouse.dblclick(n(), n());
    else if (c === 'move') await page.mouse.move(n(), n());
    else if (c === 'scroll') { await page.mouse.move(n(), n()); await page.mouse.wheel(0, n()); }
    else if (c === 'drag') {
      await page.mouse.move(n(), n()); await page.mouse.down();
      await page.mouse.move(n(), n(), { steps: 12 }); await page.mouse.up();
    } else if (c === 'key') await page.keyboard.press(a.shift());
    else if (c === 'type') await page.keyboard.type(a.shift(), { delay: 15 });
    else if (c === 'clickl') {
      const label = a.shift();
      const hit = (await find(page, label))[/^\d+$/.test(a[0] ?? '') ? n() : 0];
      if (!hit) throw new Error(`no control labelled "${label}"`);
      await page.mouse.click(hit.x, hit.y);
      log(`clicked ${hit.label.slice(0, 60)} @${hit.x},${hit.y}`);
    } else if (c === 'expect') {
      const label = a.shift();
      for (const end = Date.now() + 15000; !(await nodes(page, label)).length; await page.waitForTimeout(20)) {
        if (Date.now() > end) throw new Error(`"${label}" did not appear`);
      }
      slowest = Math.max(slowest, Date.now() - last);
    } else if (c === 'focus') {
      // A new field takes the focus a frame after it appears. Letters typed before that go elsewhere.
      const label = a.shift();
      await page.waitForFunction((l) => (document.activeElement?.getAttribute('aria-label') ?? '').includes(l), label,
        { timeout: 10000, polling: 20 }).catch(() => { throw new Error(`"${label}" did not take the focus`); });
    } else if (c === 'wait') await page.waitForTimeout(n());
    else if (c === 'labels') {
      for (const o of await nodes(page, a.shift())) {
        log(`${o.role || '-'}\t${o.label.slice(0, 70)}\t@${o.x},${o.y} ${o.w}x${o.h}${o.off ? ' disabled' : ''}${o.sel ? ` sel=${o.sel}` : ''}`);
      }
    } else if (c === 'eval') log(await page.evaluate(a.shift()));
    else throw new Error(`unknown step ${c}`);
    if (operator.has(c)) { count++; last = Date.now(); }
  }
  return { count, slowest };
}

const [mode, ...rest] = process.argv.slice(2);
if (mode === 'run') {
  const tasks = (await import('./tasks.mjs')).default;
  const unknown = rest.filter((name) => !tasks.some((t) => t.name === name));
  if (unknown.length) { console.error(`unknown task: ${unknown.join(' ')}`); process.exit(2); }
  const browser = await chromium.launch({ executablePath: env.CHROME, args });
  const context = await browser.newContext({ viewport });
  await context.addInitScript(init);
  const page = await context.newPage();
  fs.mkdirSync(out, { recursive: true });
  const rows = [['task', 'steps', 'budget', 'result ms', 'first frame ms', 'slides ms', '']];
  let failed = 0;
  for (const t of tasks.filter((t) => !rest.length || rest.includes(t.name))) {
    let row;
    try {
      const [frame, slides] = await load(page);
      const { count, slowest } = await steps(page, t.steps, () => {});
      const over = count > t.budget;
      failed += over ? 1 : 0;
      row = [t.name, count, t.budget, slowest, frame, slides, over ? 'FAIL: more steps than the budget' : 'ok'];
    } catch (e) {
      failed++;
      row = [t.name, '-', t.budget, '-', '-', '-', `FAIL: ${e.message.split('\n')[0]}`];
    }
    await page.screenshot({ path: path.join(out, `${t.name}.png`) });
    if (t.after) await steps(page, t.after, () => {}).catch(() => {});
    rows.push(row);
  }
  await browser.close();
  const width = rows[0].map((_, i) => Math.max(...rows.map((r) => String(r[i]).length)));
  const table = rows.map((r) => r.map((v, i) => (i ? String(v).padStart(width[i]) : String(v).padEnd(width[i]))).join('  ')).join('\n');
  fs.writeFileSync(path.join(out, 'report.txt'), `${table}\n`);
  console.log(`${table}\nscreenshots and report: ${out}`);
  process.exit(failed ? 1 : 0);
} else if (mode === 'serve') {
  const context = await chromium.launchPersistentContext(path.join(out, 'chrome'), {
    executablePath: env.CHROME, viewport, args: [...args, `--remote-debugging-port=${env.QA_CDP ?? 9333}`],
  });
  await context.addInitScript(init);
  await load(context.pages()[0] ?? await context.newPage());
  console.log(`ready: ${app}\nsteps: node tools/qa/qa.mjs drive STEP...   stop: Ctrl+C`);
  await new Promise(() => {});
} else if (mode === 'drive') {
  const browser = await chromium.connectOverCDP(cdp);
  const page = browser.contexts()[0].pages()[0];
  try { await steps(page, rest); } catch (e) { console.log(e.message); process.exitCode = 1; }
  process.exit(process.exitCode ?? 0);
} else {
  console.error('usage: node qa.mjs run [task...] | serve | drive STEP...');
  process.exit(2);
}
