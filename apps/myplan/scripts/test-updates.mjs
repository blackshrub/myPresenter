// Requires an already installed Release build and the local tests/server.py fixture.

import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { setTimeout as wait } from "node:timers/promises";

const { updatesPort } = JSON.parse(readFileSync("tests/service.json", "utf8"));
const [platform, device, port = String(updatesPort)] = process.argv.slice(2);
const ios = platform === "ios";
assert(ios || platform === "android");
assert(ios ? /^[a-fA-F0-9-]{36}$/.test(device) : /^emulator-\d+$/.test(device));
assert(/^\d+$/.test(port));
const pkg = "org.gkbj.myplan.test";
const origin = `http://127.0.0.1:${port}/__updates/${platform}`;
const adb = (...args) =>
  execFileSync("adb", ["-s", device, ...args], { timeout: 90000, maxBuffer: 12 * 1024 * 1024 });
const apple = (...args) => execFileSync("xcrun", ["simctl", ...args], { timeout: 90000 });
function launch() {
  if (ios) apple("launch", "--terminate-running-process", device, pkg);
  else {
    adb("shell", "am", "force-stop", pkg);
    adb("shell", "am", "start", "-W", "-n", `${pkg}/.MainActivity`);
  }
}
function screenshot(name) {
  const file = `artifacts/ota-${name}.png`;
  if (ios) apple("io", device, "screenshot", file);
  else writeFileSync(file, adb("exec-out", "screencap", "-p"));
}

async function state(mode) {
  const response = await fetch(origin + (mode ? `/${mode}` : ""), {
    method: mode ? "POST" : "GET",
    signal: AbortSignal.timeout(5000),
  });
  assert.equal(response.status, 200, "Start the disposable server with --updates dist/ota");
  return response.json();
}

async function until(ok) {
  const end = Date.now() + 90000;
  let current;
  while (Date.now() < end) {
    current = await state();
    if (ok(current)) return current;
    await wait(500);
  }
  throw Error(`OTA verification timed out ${JSON.stringify(current)}`);
}

// The app checks, downloads, restarts behind the launch screen and checks once
// more with its new ID. The same opening must show the new version.
async function attempt(mode, capture, open = launch) {
  const start = await state(mode);
  await open();
  const running = (s) => {
    const { current, embedded } = s.requests.at(-1) ?? {};
    return mode === "rollback" ? s.requests.length > 1 && current === embedded : current === start.id;
  };
  const result = await until(running);
  await wait(6000);
  screenshot(capture);
  const final = await state();
  assert.equal(final.requests.length, result.requests.length, "The app restarted more than once");
  const active = final.requests.at(-1);
  assert(active.embedded && active.current && active.runtime);
  console.log(platform, capture, active.current === active.embedded ? "embedded" : "updated", active.runtime);
  return { ...active, offered: start.id };
}
// Leave the app and return to it without closing it. The check at most once a minute applies.
async function comeBack() {
  if (ios) apple("launch", device, "com.apple.Preferences");
  else adb("shell", "input", "keyevent", "HOME");
  await wait(61000);
  if (ios) apple("launch", device, pkg);
  else adb("shell", "am", "start", "-W", "-n", `${pkg}/.MainActivity`);
}
mkdirSync("artifacts", { recursive: true });
try {
  const baseline = await attempt("baseline", "baseline");
  const applied = await attempt("offer", "applied");
  const restored = await attempt("rollback", "rollback");
  // A CI runner may reuse an older simulator binary for this fingerprint.
  // Run Maestro against this commit's OTA, not that binary's embedded JS.
  const active = await attempt("offer", "active", comeBack);
  for (const step of [applied, restored, active]) assert.equal(step.runtime, baseline.runtime);
  writeFileSync(
    "artifacts/updates.json",
    JSON.stringify({ platform, baseline, applied, restored, active }, null, 2),
  );
} finally {
  await state("hold");
}
