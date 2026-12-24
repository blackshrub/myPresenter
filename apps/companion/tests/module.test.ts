// The module in a stand-in for Companion, against a real core.
//   MYPRESENTER_CORE=target/debug/mypresenter node --test tests/*.test.ts
// The token is asked only from another computer: with MYPRESENTER_LAN, an address of this computer that is not
// loopback, that part runs too. tools/check.sh companion gives it one in a network of its own.
import assert from 'node:assert/strict';
import { type ChildProcess, spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { createInterface } from 'node:readline';
import { after, before, test } from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';
import MyPresenter from '../src/main.ts';
import { clock } from '../src/definitions.ts';

const root = resolve(import.meta.dirname, '../../..'), core = process.env.MYPRESENTER_CORE, lan = process.env.MYPRESENTER_LAN;
const TOKEN = 'test-token';
type Run = { port: number; process: ChildProcess };
const dir = mkdtempSync(join(tmpdir(), 'mp-companion-'));
const runs: ChildProcess[] = [], hosts: Host[] = [];

async function start(port = 0): Promise<Run> {
  writeFileSync(join(dir, 'settings.json'), JSON.stringify({ api: { listen: '0.0.0.0:0', token: TOKEN }, audio: { output: '' } }));
  const child = spawn(resolve(root, core!), ['--settings', join(dir, 'settings.json'), '--library', join(root, 'core/tests/data/church-autolook.json'),
    '--seconds', '0', '--api', `${lan ? '0.0.0.0' : '127.0.0.1'}:${port}`, '--bibles', join(root, 'data/bibles'), '--imports', join(dir, 'imports')],
    { stdio: ['ignore', 'pipe', 'inherit'] });
  runs.push(child);
  for await (const line of createInterface({ input: child.stdout! })) {
    const found = /^api: ws:\/\/[^/]*:(\d+)\//.exec(line);
    if (found) { child.stdout!.resume(); return { port: Number(found[1]), process: child }; }
  }
  throw new Error('the core stopped before it opened its API');
}
const stop = (child: ChildProcess) => child.exitCode !== null || child.signalCode ? Promise.resolve()
  : new Promise<void>((done) => { child.once('exit', () => done()); child.kill(); });

/** What Companion gives a module, as far as this one uses it. */
class Host {
  status = ''; reason = ''; log: string[] = [];
  readonly values: Record<string, string> = {};
  actions: Record<string, any> = {}; feedbacks: Record<string, any> = {}; presets: Record<string, any> = {}; structure: any[] = [];
  readonly module: MyPresenter;
  constructor() {
    hosts.push(this);
    const nothing = () => {};
    this.module = new MyPresenter({
      _isInstanceContext: true, id: 'test', label: 'booth', upgradeScripts: [], sharedUdpSocketHandlers: new Map(),
      updateStatus: (status: string, reason: string | null) => { this.status = status; this.reason = reason ?? ''; },
      setActionDefinitions: (all: any) => { this.actions = all; }, setFeedbackDefinitions: (all: any) => { this.feedbacks = all; },
      setPresetDefinitions: (structure: any, all: any) => { this.structure = structure; this.presets = all; },
      setVariableDefinitions: nothing, setVariableValues: (values: any) => Object.assign(this.values, values),
      checkFeedbacks: nothing, checkAllFeedbacks: nothing, checkFeedbacksById: nothing, saveConfig: nothing,
      subscribeActions: nothing, unsubscribeActions: nothing, unsubscribeFeedbacks: nothing,
    });
  }
  press(id: string, options = {}) { return this.actions[id].callback({ options }); }
  lit(id: string, options = {}): boolean { return this.feedbacks[id].callback({ options }); }
  async until(what: string, ready: () => boolean) {
    for (let i = 0; i < 400; i++) { if (ready()) return; await sleep(25); }
    assert.fail(`${what}: ${JSON.stringify([this.status, this.reason, this.values])}`);
  }
}
const slide = (host: Host, number: string) => host.until(`slide ${number}`, () => host.values.slide === number);

let booth: Run;
before(async () => { if (core) booth = await start(); });
after(async () => { for (const host of hosts) await host.module.destroy(); await Promise.all(runs.map(stop)); rmSync(dir, { recursive: true, force: true }); });

test('the time left reads like the Stage screen', () => {
  assert.deepEqual([312.4, 59, 0, -4.2, 3661].map(clock), ['5:13', '0:59', '0:00', '-0:04', '1:01:01']);
});

test('buttons change the screens and show what is on them', { skip: !core }, async () => {
  const host = new Host();
  await host.module.init({ host: '127.0.0.1', port: booth.port }, true, undefined);
  await host.until('connected', () => host.status === 'ok');
  await host.until('the display presets', () => 'display_0' in host.presets);
  host.press('timer_pause'); // no timer: nothing to pause
  assert.ok(host.lit('clear'));

  // Put a song on the screens the way the operator does.
  const socket = new WebSocket(`ws://127.0.0.1:${booth.port}/api`);
  await new Promise((done) => { socket.onopen = done; });
  socket.send(JSON.stringify({ hello: { protocolMajor: 1, protocolMinor: 89, client: 'test' } }));
  socket.send(JSON.stringify({ request: { id: '1', live: { selectPlaylist: 'test-ibadah' } } }));
  socket.send(JSON.stringify({ request: { id: '2', live: { goItem: 0 } } }));
  await slide(host, '1');
  assert.deepEqual([host.values.title, host.values.slides], ['Fajar Baru', '6']);
  assert.ok(host.lit('slide', { number: 1 }) && !host.lit('slide', { number: 2 }) && !host.lit('clear'));

  host.press('next');
  await slide(host, '2');
  host.press('previous');
  await slide(host, '1');
  host.press('slide', { number: 4 });
  await slide(host, '4');
  host.press('section', { section: 'Group' }); // the only part of this song: from the top again
  await slide(host, '1');
  host.press('next_card');
  await host.until('the next card', () => host.values.title === 'Tari Kelas Kecil');
  host.press('previous_card');
  await host.until('the card before', () => host.values.title === 'Fajar Baru');

  host.press('clear', { layer: 'LAYER_SLIDE' });
  await host.until('no slide', () => host.lit('clear') && host.values.title === '');
  host.press('undo');
  await host.until('the slide again', () => host.values.title === 'Fajar Baru');
  for (const on of [true, false]) {
    host.press('standby', { mode: 'toggle' });
    await host.until(`standby ${on}`, () => host.lit('standby') === on);
  }

  const preset = host.presets.display_1.steps[0].down[0].options.preset;
  host.press('display_preset', { preset });
  await host.until('the preset', () => host.lit('display_preset', { preset }) && host.values.display_preset === preset);
  host.press('display_preset_card');

  host.press('stage_message', { text: ' Two minutes ' });
  await host.until('the message', () => host.values.stage_message === 'Two minutes' && host.lit('stage_message'));
  host.press('stage_message', { text: '' });
  await host.until('no message', () => host.values.stage_message === '');

  host.press('timer_start', { minutes: 5 });
  await host.until('the timer', () => host.lit('timer', { state: 'running' }) && /^(5:00|4:5\d)$/.test(host.values.stage_timer!));
  host.press('timer_pause');
  await host.until('a pause', () => host.lit('timer', { state: 'paused' }));
  host.press('timer_pause');
  await host.until('running again', () => host.lit('timer', { state: 'running' }));
  host.press('timer_end');
  await host.until('no timer', () => host.values.stage_timer === '');
  assert.deepEqual(host.log, []);

  // Every ready button names actions, feedbacks and options that exist, and stands in one group.
  const placed = host.structure.flatMap((section) => section.definitions.flatMap((group: any) => group.presets));
  assert.deepEqual(placed.toSorted(), Object.keys(host.presets).toSorted());
  for (const [id, { steps, feedbacks }] of Object.entries(host.presets)) {
    for (const [kind, one] of [...steps[0].down.map((a: any) => [host.actions[a.actionId], a]), ...feedbacks.map((f: any) => [host.feedbacks[f.feedbackId], f])]) {
      assert.deepEqual(Object.keys(one.options), kind.options.map((option: any) => option.id), id);
      for (const option of kind.options) if (option.choices) assert.ok(option.choices.some((c: any) => c.id === one.options[option.id]), `${id}: ${one.options[option.id]}`);
    }
  }

  // The booth goes away: buttons forget the slide, a press is refused and is not kept for later.
  await stop(booth.process);
  await host.until('disconnected', () => host.status === 'disconnected' && host.values.title === '' && !host.lit('clear'));
  assert.throws(() => host.press('next'), /not connected/);
  booth = await start(booth.port);
  await host.until('connected again', () => host.status === 'ok');
  await sleep(300);
  assert.equal(host.values.title, '', 'the press from before did nothing');
  socket.close();
});

test('another computer needs the token', { skip: !core || !lan }, async () => {
  const host = new Host();
  await host.module.init({ host: lan!, port: booth.port }, true, { token: 'wrong' });
  await host.until('refused', () => host.status === 'authentication_failure');
  assert.throws(() => host.press('next'), /not connected/);
  await host.module.configUpdated({ host: lan!, port: booth.port }, { token: ` ${TOKEN} ` });
  await host.until('connected', () => host.status === 'ok');
  await host.module.configUpdated({ host: '', port: booth.port }, undefined);
  assert.equal(host.status, 'bad_config');
});
