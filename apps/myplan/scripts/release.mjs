// Run from apps/myplan. ship.sh calls these phases in order. Preparing never publishes.
// All writes outside this checkout require an explicit phase and the verified commit.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { randomUUID } from "node:crypto";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  realpathSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { join, resolve } from "node:path";
import {
  application,
  bundles,
  channels,
  eas,
  expoAccess,
  inspect,
  publish,
  restore,
  uuid,
  verifyBuild,
  verifyUpdates,
} from "./release-eas.mjs";
import { submit } from "./release-stores.mjs";
import { exchange, installed, probe, rehearse, site, stage, webReleases } from "./release-web.mjs";
import { checkTarget, digest, git, identity, read, tree } from "./report.mjs";
import { phones, runtimes } from "./runtime.mjs";

const verifiedReport = "artifacts/reports/web.json";
const root = () => resolve(process.env.MYPLAN_RELEASE_ROOT || "dist/releases");
const write = (path, value) => {
  const temp = `${path}.${randomUUID()}`;
  writeFileSync(temp, `${JSON.stringify(value, null, 2)}\n`, { flag: "wx", mode: 0o600 });
  renameSync(temp, path);
};
function clean() {
  assert.equal(
    git("status", "--porcelain", "--untracked-files=normal"),
    "",
    "Use a clean checkout of the verified commit",
  );
  assert(!process.env.MYPLAN_LOCAL_TEST && !process.env.MYPLAN_TEST_UPDATES, "Unset local test flags");
}

export function checkConfig(config, version, project) {
  assert.equal(config.version, version);
  assert.equal(config.name, "myPlan");
  assert.equal(config.web.shortName, config.name);
  assert.equal(config.web.name, "myPlan: Worship & Service");
  assert.equal(config.scheme, "myplan");
  assert.equal(config.slug, "myplan");
  assert.equal(config.ios.bundleIdentifier, application);
  assert.equal(config.android.package, application);
  assert.equal(config.extra.origin, site);
  assert.equal(config.runtimeVersion.policy, "fingerprint");
  if (project) {
    assert.match(project, uuid);
    assert.equal(config.extra.eas.projectId, project);
    assert.equal(config.updates.url, `https://u.expo.dev/${project}`);
    assert.equal(config.updates.checkAutomatically, "ON_ERROR_RECOVERY");
    assert.equal(config.updates.fallbackToCacheTimeout, 0);
    assert.notEqual(config.updates.enabled, false);
  } else assert.equal(config.updates.enabled, false);
}

function configuration(version) {
  const config = JSON.parse(
    execFileSync("pnpm", ["exec", "expo", "config", "--json", "--type", "public"], { encoding: "utf8" }),
  );
  const project = config.extra?.eas?.projectId;
  assert.ok(config.owner, "Missing the Expo account in apps/myplan/expo-owner");
  assert.match(project ?? "", uuid, "Missing the myPlan Expo project");
  checkConfig(config, version, project);
  const { build } = read("eas.json");
  assert.equal(build.production.channel, channels.production);
  assert.equal(build.production.android.buildType, "app-bundle");
  assert(!build.preview, "Use one production archive per platform");
  return {
    project,
    title: config.web.name,
    local: false,
  };
}

export function checkReport(report, expected, settings) {
  checkTarget("web", report, report, expected);
  assert.deepEqual(report.webConfig, settings, "Web and native configuration differ");
  return report;
}

function prepare(dir, id, settings) {
  const web = checkReport(read(verifiedReport), id, settings);
  assert.equal(tree("dist/web"), web.web, "Web changed after verification");
  const temp = mkdtempSync(join(root(), ".prepare-"));
  try {
    for (const [from, to] of [
      ["dist/web", "web"],
      [verifiedReport, "verification.json"],
    ]) {
      cpSync(from, join(temp, to), { recursive: true });
    }
    // Metadata stays in the local kit. Submission never edits a listing.
    for (const locale of ["en-US", "id"]) {
      for (const [path, file] of [
        [locale, "name.txt"],
        [join("android", locale), "title.txt"],
      ]) {
        const folder = join(temp, "metadata", path);
        mkdirSync(folder, { recursive: true });
        writeFileSync(join(folder, file), `${settings.title}\n`);
      }
    }
    const output = join(temp, "ota");
    execFileSync(
      "pnpm",
      [
        "exec",
        "expo",
        "export",
        "--platform",
        "ios",
        "--platform",
        "android",
        "--output-dir",
        output,
        "--max-workers",
        "4",
      ],
      { stdio: "inherit" },
    );
    const ota = tree(output);
    const manifest = {
      identity: id,
      ...settings,
      runtimes: runtimes(),
      launcher: "myPlan",
      metadata: tree(join(temp, "metadata")),
      web: web.web,
      baseline: web.baseline,
      ota,
      bundles: bundles(output),
      report: digest(verifiedReport),
      message: `myPlan ${id.version} ${id.commit} ${ota.slice(0, 16)}`,
    };
    write(join(temp, "manifest.json"), manifest);
    clean();
    assert.deepEqual(identity(), id);
    renameSync(temp, dir);
  } finally {
    rmSync(temp, { recursive: true, force: true });
  }
}

export function checkCandidate(dir, id, settings) {
  const manifest = read(join(dir, "manifest.json"));
  const report = join(dir, "verification.json");
  const web = checkReport(read(report), id, settings);
  assert.equal(digest(report), manifest.report);
  assert.deepEqual(manifest.identity, id);
  assert.equal(manifest.project, settings.project);
  assert.equal(manifest.title, settings.title);
  assert.equal(manifest.launcher, "myPlan");
  assert.equal(tree(join(dir, "metadata")), manifest.metadata);
  assert.equal(manifest.local, false);
  assert.equal(manifest.web, web.web);
  assert.equal(manifest.baseline, web.baseline);
  assert.equal(tree(join(dir, "web")), web.web);
  const ota = join(dir, "ota");
  assert.equal(tree(ota), manifest.ota);
  assert.equal(manifest.message, `myPlan ${id.version} ${id.commit} ${manifest.ota.slice(0, 16)}`);
  assert.deepEqual(bundles(ota), manifest.bundles);
  return manifest;
}

export function authorize(commit, candidate, access) {
  assert.equal(commit, candidate.identity.commit, "Pass the exact verified commit for this release phase");
  assert.match(candidate.project ?? "", uuid, "Use the verified myPlan Expo project");
  assert(access, "Sign in to Expo on this server");
}

function build(profile, candidate) {
  const builds = eas("build", "--platform", "all", "--profile", profile, "--wait", "--freeze-credentials");
  return Object.fromEntries(
    phones.map((p) => {
      const id = builds.find((row) => row.platform.toLowerCase() === p)?.id;
      assert.match(id, uuid);
      const row = eas("build:view", id);
      assert.equal(row.gitCommitHash, candidate.identity.commit);
      assert.equal(verifyBuild(row, p, candidate, profile), id);
      return [p, id];
    }),
  );
}

// Both build scripts put their archive here. An EAS build is named by its ID.
const archives = (dir, { identity: { commit } }) =>
  Object.fromEntries(
    phones.map((p) => [p, join(dir, p, "production", `myPlan-${commit}.${p === "ios" ? "ipa" : "aab"}`)]),
  );
// The runtimes of the last builds sent to both stores. An OTA reaches only these.
const storeFile = (dir) => join(dir, "..", "store.json");
const storeBuilds = (dir) => (existsSync(storeFile(dir)) ? read(storeFile(dir)) : {});
export const newNative = (store, candidate) =>
  phones.filter((p) => store[p]?.runtime !== candidate.runtimes[p]);

export async function operate(command, dir, candidate, state, save, ops = {}) {
  const { readChannel, checkSite = probe, link = process.env.MP_PLAN_EXPO_DIR } = ops;
  // Development already exercised both clients. Submit the signed production
  // pair directly, independently of the OTA channels and the live site.
  if (command === "submit") {
    const env = ops.env ?? process.env;
    const builds = env.MYPLAN_STORE_BUILDS
      ? JSON.parse(env.MYPLAN_STORE_BUILDS)
      : (state["build-production"] ?? archives(dir, candidate));
    await submit(builds, candidate, state, save, ops);
    const { commit, version } = candidate.identity;
    write(
      storeFile(dir),
      Object.fromEntries(phones.map((p) => [p, { version, commit, runtime: candidate.runtimes[p] }])),
    );
    return { submitted: state.submitted, review: state.review };
  }
  const remote = () => inspect("production", candidate, readChannel);
  const ota = join(dir, "ota");
  const next = stage(dir, link, candidate);
  const website = () => installed(link, webReleases(link));
  const check = async () => {
    assert.deepEqual(website(), next);
    await checkSite(next);
    assert.deepEqual(verifyUpdates(await remote(), candidate), state.live, "Production update changed");
  };
  const rollback = async () => {
    assert(state.previous, "No saved deployment to restore");
    const { web, updates } = state.previous;
    const active = website();
    if (active.root !== web.root) {
      assert.deepEqual(active, next, "Another Web release is active");
      exchange(link, next, web);
    }
    await restore(updates, candidate, ops);
    assert.deepEqual(website(), web);
    await checkSite(web);
    delete state.live;
    state.rolledBack = true;
    save();
  };
  switch (command) {
    case "build-production": {
      state[command] ??= build("production", candidate);
      save();
      return state[command];
    }
    case "promote": {
      const missing = newNative(storeBuilds(dir), candidate);
      assert(!missing.length, `Send a new native build to the store first: ${missing.join(", ")}`);
      if (state.live) {
        await check();
        return state.live;
      }
      const active = website();
      await checkSite(active);
      const current = await remote();
      if (!state.previous || state.rolledBack) {
        assert.notEqual(active.root, next.root, "Missing the previous Web release");
        assert(!phones.some((p) => current[p]?.message === candidate.message), "Missing the previous update");
        // Rehearse the switch both ways before the first public write.
        await (ops.checkPair ?? rehearse)(dir, candidate, active);
        assert.deepEqual(website(), active, "Web changed during rehearsal");
        state.previous = { web: active, updates: current };
        state.rolledBack = false;
        save(); // Persist both restore points before the first public write.
      }
      const { web, updates } = state.previous;
      if (active.root !== next.root) assert.deepEqual(active, web, "Web release changed");
      try {
        state.live = await publish("production", candidate, ota, updates, ops);
        if (active.root !== next.root) exchange(link, web, next);
        await check();
        save();
        return state.live;
      } catch (error) {
        try {
          await rollback();
        } catch {
          throw Error(
            "Deployment interrupted. Check Web and both channels. Re-run rollback with this commit.",
          );
        }
        throw error;
      }
    }
    case "verify":
      assert(state.live, "No promotion recorded");
      await check();
      return state.live;
    case "rollback":
      await rollback();
      return { restored: true };
    default:
      throw Error("Unknown myPlan phase");
  }
}

async function main(command, commit) {
  assert(command, "Select prepare, plan, build-production, submit, promote, verify or rollback");
  Object.assign(process.env, {
    NODE_ENV: "production",
    CI: "1",
    EXPO_NO_DOTENV: "1",
    EXPO_NO_TELEMETRY: "1",
    SENTRY_DISABLE_AUTO_UPLOAD: "true",
  });
  clean();
  const id = identity();
  const settings = configuration(id.version);
  const dir = join(root(), id.commit);
  if (command === "prepare") {
    mkdirSync(root(), { recursive: true });
    if (!existsSync(dir)) prepare(dir, id, settings);
    assert.equal(
      digest(verifiedReport),
      digest(join(dir, "verification.json")),
      "Another report is staged. Use an empty release root.",
    );
  }
  const candidate = checkCandidate(dir, id, settings);
  assert.deepEqual(candidate.runtimes, runtimes(), "Native fingerprint changed");
  const fingerprint = digest(join(dir, "manifest.json"));
  const rehearsal = join(dir, "rehearsal.json");
  if (command === "prepare") {
    // The controlled test export stays in CI, outside the release directory.
    await rehearse(dir, candidate, { root: realpathSync("dist/baseline"), hash: candidate.baseline });
    write(rehearsal, { fingerprint });
    return {
      prepared: id.commit,
      web: candidate.web,
      ota: candidate.ota,
      runtimes: candidate.runtimes,
      linked: !!settings.project,
      rollback: "verified on loopback",
    };
  }
  assert.equal(read(rehearsal).fingerprint, fingerprint, "Rehearse the exact candidate before release");
  if (command === "plan") {
    const build = newNative(storeBuilds(dir), candidate);
    return { path: build.length ? "native" : "ota", build, runtimes: candidate.runtimes };
  }
  authorize(commit, candidate, expoAccess());
  clean();
  const receipt = join(dir, "state.json");
  const state = existsSync(receipt) ? read(receipt) : { fingerprint };
  assert.equal(state.fingerprint, fingerprint);
  return operate(command, dir, candidate, state, () => write(receipt, state));
}

if (import.meta.main) {
  try {
    console.log(JSON.stringify(await main(...process.argv.slice(2)), null, 2));
  } catch (error) {
    // Keep signed URLs, credentials, and EAS output out of runner logs.
    console.error(
      `myPlan held. ${error.code === "ENOENT" ? "Missing a release tool or staged artifact" : error.message.split("\n")[0]}`,
    );
    process.exitCode = 1;
  }
}
