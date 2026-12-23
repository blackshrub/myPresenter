import test from 'node:test';
import assert from 'node:assert/strict';
import { clock, command, disconnected, draftLifetime, freshDraft, invitation, kind, receive, rehearsal, resumeIndex, uploadStart } from '../src/protocol.ts';

const first = { page: 1, pages: 3, seq: 7, prev: false, next: true };

test('codes and verified links open the same invitation', () => {
  for (const value of [' A123 ', 'a123', 'https://presenter.gkbj.org/A123/']) assert.equal(invitation(value), 'a123');
  for (const value of ['a1234', '1111', 'https://presenter.gkbj.org.fake/a123', 'https://presenter.gkbj.org/a123?x=1', 'http://presenter.gkbj.org/a123'])
    assert.equal(invitation(value), undefined);
});

test('live status supersedes an old date or prior run', () => {
  const today = '2026-12-16';
  assert.equal(kind({ date: today, finished: true, locked: true }, today), 0);
  assert.equal(kind({ date: today }, today), 1);
  assert.equal(kind({ date: '2026-12-17' }, today), 1);
  assert.equal(kind({ date: '' }, today), 1);
  assert.equal(kind({ date: '', finished: true }, today), 2);
  assert.equal(kind({ date: today }, '2026-12-17'), 2);
  assert.equal(kind({ date: '2026-12-15' }, today), 2);
  assert.equal(kind({ date: today, finished: true }, today), 2);
});

test('switching networks never replays an unconfirmed tap or restores an old timer', () => {
  const lost = disconnected({ position: first, timer: [30, true], pending: true });
  assert.equal(lost.reconnecting, true);
  assert.equal(lost.timer, undefined);
  assert.equal(lost.position, first);
  assert.equal(disconnected(lost).position, first);
  assert.equal(receive(lost, first).reconnecting, undefined);
  assert.equal(receive(lost, { standby: true, locked: false }).position, undefined);
  assert.equal(lost.pending, undefined);
  assert.equal(command(receive(lost, { pulse: true }), 'next'), undefined);
  assert.equal(command(receive(lost, { timer: [22, true] }), 'next'), undefined);
  assert.equal(command(receive(lost, { ...first, seq: 1 }), 'next'), 'next 1');
  assert.equal(disconnected({wait: {standby: true, locked: true, getReady: true}}).wait.stale, true);
});

test('only a confirmed new position releases a pending step', () => {
  const live = receive({}, first);
  assert.equal(command(live, 'prev'), undefined);
  assert.equal(command(live, 'next'), 'next 7');
  const pending = { ...live, pending: true };
  assert.equal(receive(pending, { pulse: true }), pending);
  const waiting = receive({}, { standby: true, current: 0, locked: true });
  assert.equal(receive(waiting, { pulse: true }), waiting);
  const tick = receive(pending, { timer: [125, true] });
  assert.equal(command(tick, 'next'), undefined);
  assert.equal(command(receive(tick, first), 'next'), undefined);
  const advanced = receive(tick, { ...first, seq: 8, page: 2, prev: true });
  assert.equal(command(advanced, 'prev'), 'prev 8');
  assert.equal(advanced.timer[0], 125);
  assert.equal(receive(advanced, first).position.page, 2);
  assert.equal(clock(125), '02:05');
  assert.equal(clock(-3672), '−1:01:12');
});

test('standby, video and disconnection do not retain a live command or timer', () => {
  const live = { position: first, timer: [10, true] };
  for (const next of [receive(live, { standby: true, locked: true, stale: true }),
    receive(live, { videoCue: { playing: true } }), receive({}, { timer: [10, true] })]) {
    assert.equal(command(next, 'next'), undefined);
    assert.equal(next.position, undefined);
  }
});

test('practice follows booth order and otherwise honours builds, hidden pages and clips', () => {
  const info = { files: [
    { version: 'talk', check: { pages: 3, hidden: [2], builds: [[false,true],[false],[false]] } },
    { version: 'clip', kind: 'video', after: 1, check: { state: 'ok' } },
  ] };
  assert.deepEqual(rehearsal(info).map(x => [x.version,x.n]), [['talk',1],['talk',1],['clip',0],['talk',3]]);
  const order = [{ version: 'talk', n: 3 }];
  assert.deepEqual(rehearsal({ ...info, order }), order);
});

test('resume only the matching prefix, never skip changed files', () => {
  const pending = { batch: 'ab', total: 3, received: ['one', 'two'] };
  const files = ['one', 'two', 'three'];
  assert.equal(resumeIndex(pending, 'ab', files), 2);
  assert.equal(resumeIndex(pending, 'ab', ['two', 'one', 'three']), 0);
  assert.equal(resumeIndex(pending, 'ac', files), 0);
  assert.equal(resumeIndex({ ...pending, failed: true }, 'ab', files), 0);
});

test('a tap from the prior render cannot step a replacement socket with the same sequence', () => {
  const next = receive(disconnected({ position: first }), { ...first });
  assert.equal(command(next, 'next', first), undefined);
  assert.equal(command(next, 'next', next.position), 'next 7');
  for (const invalid of [{ page: 1.5 }, { pages: undefined }, { page: 0 }])
    assert.throws(() => receive({}, { ...first, ...invalid }), /Invalid slide/);
});

test('restore only the verified prefix on the same unlocked pairing before expiry', () => {
  const draft = { created: Date.now(), scope: 'owner', batch: 'set', hashes: ['a', 'b', 'c'], names: ['1', '2', '3'] };
  const upload = { total: 3, batch: 'set', received: ['a', 'b'] };
  const info = { uploadScope: 'owner', upload };
  assert.equal(uploadStart(info, draft, true), 2);
  assert.equal(uploadStart({ ...info, upload: undefined }, draft, true), 0);
  assert.equal(freshDraft(draft, draft.created + draftLifetime), false);
  assert.equal(freshDraft(draft, draft.created - 1), false);
  assert.equal(uploadStart(info, { ...draft, created: 0 }, true), undefined);
  assert.equal(uploadStart(info, { ...draft, hashes: ['b', 'a', 'c'] }, true), undefined);
  for (const change of [{ uploadScope: 'reissued' }, { uploadScope: undefined }, { locked: true }, { preparing: {} }])
    assert.equal(uploadStart({ ...info, ...change }, draft, true), undefined);
  for (const change of [{ failed: true }, { total: 4 }, { batch: 'other' }, { received: ['a', 'x'] }])
    assert.equal(uploadStart({ ...info, upload: { ...upload, ...change } }, draft, true), undefined);
  const replacing = { ...draft, batch: 'new', before: 'set:2' };
  assert.equal(uploadStart(info, replacing, true), undefined);
  assert.equal(uploadStart(info, replacing, false), 0);
  assert.equal(uploadStart({ ...info, upload: undefined }, replacing, false), undefined);
});
