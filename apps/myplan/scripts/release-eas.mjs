import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { basename, isAbsolute, join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { site } from "./release-web.mjs";
import { digest, read } from "./report.mjs";
import { phones } from "./runtime.mjs";

export const application = "org.gkbj.myplan";
export const channels = { production: "myplan-production" };
export const uuid = /^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i;

// EXPO_TOKEN, or the account signed in on this server, as the EAS CLI uses it.
export function expoAccess(env = process.env, file = join(homedir(), ".expo/state.json")) {
  if (env.EXPO_TOKEN) return { Authorization: `Bearer ${env.EXPO_TOKEN}` };
  const secret = existsSync(file) && read(file).auth?.sessionSecret;
  return secret ? { "expo-session": secret } : undefined;
}

export function eas(command, ...args) {
  const interactiveFlags = command === "build:view" ? [] : ["--non-interactive"];
  try {
    const raw = execFileSync("eas", [command, ...args, ...interactiveFlags, "--json"], {
      stdio: "pipe",
      encoding: "utf8",
      maxBuffer: 32 * 1024 * 1024,
      env: { ...process.env, CI: "1", EXPO_NO_TELEMETRY: "1" },
    });
    return JSON.parse(raw);
  } catch {
    // Never print the CLI's raw build object, signed URLs or environment.
    throw Error(`EAS ${command} did not return a verified result`);
  }
}

const both = (fn) => Object.fromEntries(phones.map((platform) => [platform, fn(platform)]));
export function bundles(dir) {
  const meta = read(join(dir, "metadata.json"));
  assert.equal(meta.bundler, "metro");
  return both((platform) => {
    const { bundle, assets } = meta.fileMetadata[platform];
    assert.match(bundle, new RegExp(`^_expo/static/js/${platform}/[a-zA-Z0-9_.-]+\\.hbc$`));
    assert(assets.length > 0);
    return {
      hash: digest(join(dir, bundle)),
      assets: [
        ...new Set(
          assets.map(({ path }) => {
            assert.match(path, /^assets\/[a-f0-9]{32,64}$/);
            return digest(join(dir, path));
          }),
        ),
      ].sort(),
    };
  });
}

export function verifyBuild(row, platform, candidate, profile) {
  assert.match(row.id, uuid);
  assert.equal(row.app.id, candidate.project);
  assert.equal(row.appIdentifier, application);
  assert.equal(row.platform.toLowerCase(), platform);
  assert.equal(row.status, "FINISHED");
  assert(!row.isForIosSimulator, "Use a device build for EAS delivery");
  assert.equal(profile, "production");
  assert.equal(row.distribution, "STORE");
  assert.equal(row.buildProfile, profile);
  assert.equal(row.updateChannel.name, channels[profile]);
  assert.equal(row.appVersion, candidate.identity.version);
  assert.equal(row.runtime.version, candidate.runtimes[platform], `${platform} requires a new native build`);
  return row.id;
}

/** A trusted build host writes a receipt only after checking its signed archive.
 * Keep both files together in private storage. Recheck the bytes before use.
 * The installed pair may precede a compatible JS update. Submission is stricter.
 */
export function resolveBuild(id, platform, candidate, profile, run = eas) {
  if (isAbsolute(id)) {
    assert.equal(profile, "production");
    const info = read(`${id}.json`);
    assert.match(info.commit, /^[0-9a-f]{40}$/);
    assert.notEqual(info.distribution, "internal");
    const extension = platform === "ios" ? "ipa" : "aab";
    assert.equal(basename(id), `myPlan-${info.commit}.${extension}`);
    assert.equal(info.application, application);
    assert.equal(info.project, candidate.project);
    assert.equal(info.channel, channels[profile]);
    assert.equal(info.platform, platform);
    assert.equal(info.version, candidate.identity.version);
    assert.equal(info.runtime, candidate.runtimes[platform], `${platform} requires a new native build`);
    assert.match(info.sha256, /^[0-9a-f]{64}$/);
    assert.equal(digest(id), info.sha256, "The signed archive changed");
    return { file: id, id: info.sha256, commit: info.commit, number: info.build };
  }
  assert.match(id, uuid);
  const row = run("build:view", id);
  assert.equal(verifyBuild(row, platform, candidate, profile), id);
  return { row, id, commit: row.gitCommitHash, number: row.appBuildVersion };
}

export function installations(ids, candidate, profile, run = eas) {
  return both((platform) => resolveBuild(ids[platform], platform, candidate, profile, run).id);
}

// channel:view returns only one group. The app's iOS and Android fingerprints
// can differ. Read the same fields as EAS CLI in one filtered query, keyed by
// the two installed runtimes. Never guess that the other platform is embedded.
const query = `query myPlanChannel($project:String!, $name:String!, $ios:UpdatesFilter!, $android:UpdatesFilter!) {
  app { byId(appId:$project) { id updateChannelByName(name:$name) {
    name isPaused branchMapping
    updateBranches(offset:0,limit:5) {
      id name
      ios:updateGroups(offset:0,limit:1,filter:$ios) { ...receipt }
      android:updateGroups(offset:0,limit:1,filter:$android) { ...receipt }
    }
  } } }
}
fragment receipt on Update {
  id group platform message gitCommitHash runtime { version }
  isRollBackToEmbedded manifestFragment environment isGitWorkingTreeDirty
  rolloutPercentage rolloutControlUpdate { id }
}`;

async function channelData(variables) {
  const access = expoAccess();
  assert(access, "Sign in to Expo on this server");
  const reply = await fetch("https://api.expo.dev/graphql", {
    method: "POST",
    redirect: "error",
    signal: AbortSignal.timeout(30000),
    headers: { "Content-Type": "application/json", ...access },
    body: JSON.stringify({ query, variables }),
  });
  assert(reply.ok, "Cannot read EAS channel");
  const { data, errors } = await reply.json();
  assert(
    !errors?.length && data?.app?.byId?.id === variables.project,
    "Could not verify project and channel",
  );
  return data.app.byId.updateChannelByName;
}

export async function inspect(profile, candidate, readChannel = channelData) {
  const name = channels[profile];
  const info = await readChannel({
    project: candidate.project,
    name,
    ...both((p) => ({ platform: p.toUpperCase(), runtimeVersions: [candidate.runtimes[p]] })),
  });
  assert.equal(info?.name, name);
  assert.equal(info.isPaused, false, "Channel is paused");
  const { data } = JSON.parse(info.branchMapping);
  const branch = info.updateBranches.find((b) => b.name === name);
  assert(
    branch?.id &&
      data.length === 1 &&
      data[0].branchMappingLogic === "true" &&
      data[0].branchId === branch.id,
    "Check channel mapping",
  );
  return both((platform) => {
    const groups = branch[platform];
    if (groups.length === 0) return null;
    assert.equal(groups.length, 1);
    const row = groups[0].find((r) => r.platform === platform);
    assert.equal(row?.runtime?.version, candidate.runtimes[platform]);
    assert(
      (row.rolloutPercentage == null || row.rolloutPercentage === 100) && !row.rolloutControlUpdate,
      "A rollout is active",
    );
    assert.match(row.id, uuid);
    assert.match(row.group, uuid);
    const proof = { id: row.id, group: row.group, message: row.message, commit: row.gitCommitHash };
    if (row.isRollBackToEmbedded) return { ...proof, embedded: true };
    const fragment = JSON.parse(row.manifestFragment);
    const config = fragment.extra.expoClient;
    const hex = (asset) => {
      const value = Buffer.from(asset.fileSHA256, "base64url").toString("hex");
      assert.match(value, /^[0-9a-f]{64}$/);
      return value;
    };
    return {
      ...proof,
      version: config.version,
      origin: config.extra.origin,
      project: config.extra.eas.projectId,
      environment: row.environment,
      dirty: row.isGitWorkingTreeDirty !== false,
      bundle: { hash: hex(fragment.launchAsset), assets: [...new Set(fragment.assets.map(hex))].sort() },
    };
  });
}

export function verifyUpdates(pair, candidate) {
  return both((platform) => {
    const row = pair[platform];
    assert(row && !row.embedded && !row.dirty, `Missing or dirty ${platform} update`);
    assert.equal(row.commit, candidate.identity.commit);
    assert.equal(row.version, candidate.identity.version);
    assert.equal(row.message, candidate.message);
    assert.equal(row.project, candidate.project);
    assert.equal(row.origin, site);
    assert.equal(row.environment, "production");
    assert.deepEqual(row.bundle, candidate.bundles[platform], `${platform} OTA content mismatch`);
    return row.id;
  });
}
async function confirm(readBack) {
  for (let attempt = 0; ; attempt++) {
    try {
      return await readBack();
    } catch (e) {
      if (attempt === 3) throw e;
      await delay(1000 * 2 ** attempt);
    }
  }
}

export async function publish(profile, candidate, dir, before, { run = eas, readChannel } = {}) {
  const read = () => inspect(profile, candidate, readChannel);
  const current = await read();
  if (phones.every((p) => current[p]?.message === candidate.message))
    return verifyUpdates(current, candidate);
  assert.deepEqual(current, before, "The remote branch changed before publication");
  // A lost CLI response is ambiguous. Re-read both manifests before retrying.
  try {
    run(
      "update",
      "--branch",
      channels[profile],
      "--environment",
      "production",
      "--platform",
      "all",
      "--input-dir",
      dir,
      "--skip-bundler",
      "--message",
      candidate.message,
    );
  } catch {
    /* Confirmation below decides the outcome. */
  }
  return confirm(async () => verifyUpdates(await read(), candidate));
}

export async function restore(previous, candidate, { run = eas, readChannel } = {}) {
  const message = `Restore before ${candidate.identity.commit}`;
  const branch = channels.production;
  const read = () => inspect("production", candidate, readChannel);
  const restored = (row, old) =>
    row?.id === old?.id ||
    (row?.message === message &&
      (old?.bundle ? row.bundle?.hash === old.bundle.hash && row.project === old.project : row.embedded));
  const current = await read();
  // Check ownership of both targets before the first remote write.
  for (const platform of phones) {
    const row = current[platform],
      old = previous[platform];
    if (restored(row, old)) continue;
    assert.equal(row?.message, candidate.message, "Another release owns the channel");
    if (old?.bundle) assert.equal(old.project, candidate.project);
  }
  for (const platform of phones) {
    const row = current[platform],
      old = previous[platform];
    if (restored(row, old)) continue;
    const params = ["--platform", platform, "--message", message];
    try {
      if (old?.bundle)
        run("update:republish", "--group", old.group, "--destination-branch", branch, ...params);
      else
        run(
          "update:roll-back-to-embedded",
          "--branch",
          branch,
          "--runtime-version",
          candidate.runtimes[platform],
          ...params,
        );
    } catch {
      /* Confirm by content, including after a lost response. */
    }
    await confirm(async () => {
      const now = (await read())[platform];
      assert(restored(now, old), `Rollback not confirmed on ${platform}`);
      if (old?.bundle) assert.deepEqual(now.bundle, old.bundle);
    });
  }
  const result = await read();
  for (const platform of phones) {
    assert(restored(result[platform], previous[platform]), `Rollback changed on ${platform}`);
    if (previous[platform]?.bundle) assert.deepEqual(result[platform].bundle, previous[platform].bundle);
  }
}
