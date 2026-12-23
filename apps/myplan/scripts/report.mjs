import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { appendFileSync, lstatSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { phones } from "./runtime.mjs";

export const targets = ["web", ...phones];
export const read = (path) => JSON.parse(readFileSync(path, "utf8"));
export const sha = (bytes) => createHash("sha256").update(bytes).digest("hex");
export const digest = (path) => sha(readFileSync(path));
export const git = (...args) => execFileSync("git", args, { encoding: "utf8" }).trim();
export function tree(dir) {
  const files = {};
  for (const name of readdirSync(dir, { recursive: true }).sort()) {
    const path = join(dir, name);
    const stat = lstatSync(path);
    if (stat.isDirectory()) continue;
    assert(stat.isFile(), "Expected regular release files");
    files[name.replaceAll("\\", "/")] = digest(path);
  }
  assert(Object.keys(files).length, "Empty export");
  return sha(JSON.stringify(files));
}
export function identity() {
  return {
    commit: git("rev-parse", "HEAD"),
    version: read("package.json").version,
    contract: digest("../../contracts/myplan/openapi.yaml"),
    scenario: digest("tests/service.json"),
  };
}
function browser(name) {
  const { stats, errors } = read(`artifacts/${name}.json`);
  assert.deepEqual(errors, []);
  assert(
    stats.expected > 0 && !stats.unexpected && !stats.flaky && !stats.skipped,
    "Incomplete Chromium run",
  );
  return stats.expected;
}
// The gate compares the *observed* gateway features, traffic and checksums,
// including the real booth run. A visible action or an HTTP 200 is insufficient.
export function expectedJourney() {
  const s = read("tests/service.json");
  const original = readFileSync(`tests/${s.file}`);
  const receipt = (name, bytes) => ({
    name,
    digest: sha(bytes),
    bytes: bytes.length,
    arrived: true,
    selected: name === s.file,
  });
  const drive = Buffer.from(original.toString("latin1").replace("(myPlan)", "(Drive!)"), "latin1");
  assert.notEqual(sha(original), sha(drive));
  return {
    protocol: s.protocol,
    confirmed: true,
    categories: true,
    edited: true,
    operations: [...s.operations].sort(),
    features: [...s.boothFeatures, "drive", "editNewDraft"].sort(),
    receipts: [receipt(s.driveFile, drive), receipt(s.file, original)].sort((a, b) =>
      a.name < b.name ? -1 : 1,
    ),
  };
}
const stages = (target) => [
  ...read("tests/service.json").journey,
  ...(target === "web" ? [] : ["pdf-share", "incoming", "templates", "bahasa"]),
];
function observe(target, folder) {
  const journey = read(join(folder, "journey.json"));
  assert.deepEqual(journey, expectedJourney(), `${target} did not complete the common PIC flow`);
  const evidence = {};
  for (const name of stages(target)) {
    const path = join(folder, "screenshots", `${name}.png`);
    evidence[name] = digest(path);
  }
  execFileSync(
    process.env.PYTHON || "python3",
    ["tests/check-marks.py", join(folder, "screenshots/drive-available.png")],
    { stdio: "inherit" },
  );
  return { journey, evidence };
}
function receipt(target) {
  const root = process.env.MYPLAN_EVIDENCE || "artifacts";
  const common = {
    target,
    ...observe(target, target === "web" ? join(root, "web") : root),
    identity: identity(),
    fixture: tree("dist/ota"),
    runtimes: read("dist/ota/runtime.json"),
  };
  if (target === "web") {
    const booth = observe(target, join(root, "booth"));
    assert.deepEqual(booth.journey, common.journey);
    const tests = read(join(root, "components.json"));
    assert(tests.success && tests.numPassedTests > 0 && tests.numPassedTests === tests.numTotalTests);
    return {
      ...common,
      boothEvidence: booth.evidence,
      web: tree("dist/web"),
      webConfig: read("dist/web-build.json"),
      baseline: tree("dist/baseline"),
      browser: browser("browser"),
      booth: browser("booth"),
      components: tests.numPassedTests,
    };
  }
  const { platform, baseline, applied, restored, active } = read(join(root, "updates.json"));
  assert.equal(platform, target);
  for (const step of [baseline, applied, restored, active]) {
    assert.equal(step.runtime, common.runtimes[target]);
    assert.equal(step.embedded, baseline.embedded);
  }
  for (const step of [baseline, applied, active]) assert.equal(step.current, step.offered);
  assert.equal(restored.current, baseline.embedded);
  assert.notEqual(active.current, active.embedded);
  return {
    ...common,
    measurements: readFileSync(join(root, "measurements.txt"), "utf8").trim().split("\n"),
  };
}

export function checkTarget(target, report, first, expected) {
  assert.equal(report.target, target);
  assert.deepEqual(report.identity, expected, "Commit, contract, scenario or product version mismatch");
  assert.match(report.fixture, /^[a-f0-9]{64}$/);
  assert.equal(report.fixture, first.fixture, "Mismatched fixture exports");
  assert.deepEqual(report.runtimes, first.runtimes);
  assert.deepEqual(report.journey, expectedJourney(), `${target} capabilities, actions or receipt mismatch`);
  for (const name of stages(target)) {
    assert.match(report.evidence[name], /^[a-f0-9]{64}$/, `${target} missing ${name}`);
    if (target === "web") assert.match(report.boothEvidence[name], /^[a-f0-9]{64}$/, `booth missing ${name}`);
  }
  if (target === "web") {
    assert.equal(report.webConfig.local, false, "Web was exported for a test server");
    assert(report.components > 0 && report.browser > 0 && report.booth > 0);
    for (const key of ["web", "baseline"]) assert.match(report[key], /^[a-f0-9]{64}$/);
    assert.notEqual(report.web, report.baseline, "Use two different Web exports for the rollback test");
  } else {
    assert.match(report.runtimes[target], /^[a-f0-9]{40}$/);
    assert.equal(report.measurements.length, 3);
    const radius = read("tests/service.json").buttonRadius;
    for (const [index, stage] of ["baseline", "rollback", "active"].entries()) {
      const result = /^OTA (baseline|rollback|active) radius (\d+\.\d) expected (\d+)$/.exec(
        report.measurements[index],
      );
      const expected = stage === "baseline" ? 8 : radius;
      assert.equal(result?.[1], stage, `${target} missing ${stage}`);
      assert.equal(Number(result[3]), expected);
      assert(Math.abs(Number(result[2]) - expected) < 1.5, `${target} mismatched control radius on ${stage}`);
    }
  }
}
export function combined(reports, expected) {
  for (const target of targets) checkTarget(target, reports[target], reports.web, expected);
  return { schema: 1, identity: expected, reports };
}

if (import.meta.main) {
  const cmd = process.argv[2];
  const folder = "artifacts/reports";
  mkdirSync(folder, { recursive: true });
  if (cmd === "combine") {
    const result = combined(
      Object.fromEntries(targets.map((t) => [t, read(join(folder, `${t}.json`))])),
      identity(),
    );
    const {
      identity: { commit, version, contract },
      reports: { web },
    } = result;
    const message = [
      `## myPlan ${version}`,
      `Commit \`${commit}\` · OpenAPI \`${contract}\``,
      "",
      `Matched ${web.journey.features.length} capabilities and ${stages("web").length} shared checkpoints on Web, iOS and Android. Booth protocol ${web.journey.protocol} confirmed two distinct PDF checksums and the selected Drive presentation.`,
      "",
      "| Target | Passed |",
      "|---|---|",
      "| Web | " +
        web.browser +
        " Chromium, " +
        web.booth +
        " booth, " +
        web.components +
        " component tests |",
      ...phones.map(
        (name) => `| ${name} | Maestro, PDF, OTA, rollback, reapply · \`${web.runtimes[name]}\` |`,
      ),
      "",
      "The candidate passed verification. Publication requires a separate release authorization.",
      "",
    ].join("\n");
    writeFileSync("artifacts/verification.json", `${JSON.stringify(result, null, 2)}\n`);
    console.log(message);
    if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, message);
  } else {
    assert(targets.includes(cmd));
    writeFileSync(join(folder, `${cmd}.json`), `${JSON.stringify(receipt(cmd), null, 2)}\n`);
  }
}
