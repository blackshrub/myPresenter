// Stage both signed archives before either store gets one. Then Google Play gives the new
// version to everyone, and Apple gets it for review. Neither switches the website.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { copyFileSync, createWriteStream, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { pipeline } from "node:stream/promises";
import { appStoreClient, sendToReview, uploadBuild } from "./release-apple.mjs";
import { application, eas, resolveBuild } from "./release-eas.mjs";
import { playClient, toProduction } from "./release-play.mjs";
import { digest, read } from "./report.mjs";
import { phones } from "./runtime.mjs";

function playArgs(file, key) {
  return [
    "supply",
    "--json_key",
    key,
    "--package_name",
    application,
    "--aab",
    file,
    "--track",
    "internal",
    "--release_status",
    "draft",
    "--skip_upload_metadata",
    "true",
    "--skip_upload_changelogs",
    "true",
    "--skip_upload_images",
    "true",
    "--skip_upload_screenshots",
    "true",
  ];
}

async function archive(row, platform, file) {
  try {
    let url = new URL(row.artifacts.applicationArchiveUrl);
    for (let count = 0; count < 5; count++) {
      assert.equal(url.protocol, "https:");
      const reply = await fetch(url, { redirect: "manual", signal: AbortSignal.timeout(300000) });
      if ([301, 302, 303, 307, 308].includes(reply.status)) {
        await reply.body?.cancel();
        const location = reply.headers.get("location");
        assert(location);
        url = new URL(location, url);
        continue;
      }
      assert.equal(reply.status, 200);
      await pipeline(reply.body, createWriteStream(file, { flags: "wx", mode: 0o600 }));
      execFileSync("unzip", ["-tqq", file]);
      const files = execFileSync("unzip", ["-Z1", file], { encoding: "utf8", maxBuffer: 16 * 1024 * 1024 });
      assert.match(
        files,
        platform === "ios"
          ? /^Payload\/[^/]+\.app\/Info\.plist$/m
          : /^base\/manifest\/AndroidManifest\.xml$/m,
      );
      return;
    }
  } catch {
    /* Never print an archive URL or a credential. */
  }
  throw Error(`Missing or invalid signed archive for ${platform}`);
}

// The team that owns the store keys also has the locked fastlane bundle.
function fastlane(args, team) {
  try {
    execFileSync(team ? "bundle" : "fastlane", team ? ["exec", "fastlane", ...args] : args, {
      cwd: team,
      stdio: "ignore",
      env: { ...process.env, FASTLANE_OPT_OUT_USAGE: "1", FASTLANE_SKIP_UPDATE_CHECK: "1" },
    });
  } catch {
    throw Error(`Fastlane did not confirm ${args[0]}. Check the store before retrying.`);
  }
}

// Only credential paths and Apple key metadata may come from a team submit
// profile. Both application identifiers always come from the verified build.
function storeKeys(env) {
  let android = env.MYPLAN_PLAY_KEY;
  let apple;
  try {
    if (env.MYPLAN_STORE_CONFIG) {
      assert(!env.MYPLAN_APP_STORE_KEY && !android);
      const source = resolve(env.MYPLAN_STORE_CONFIG);
      const profile = read(source).submit.production;
      const { ascApiKeyPath, ascApiKeyId, ascApiKeyIssuerId } = profile.ios;
      assert(ascApiKeyId && ascApiKeyIssuerId);
      const key = readFileSync(resolve(dirname(source), ascApiKeyPath), "utf8");
      apple = { key_id: ascApiKeyId, issuer_id: ascApiKeyIssuerId, key };
      android = resolve(dirname(source), profile.android.serviceAccountKeyPath);
    } else apple = read(env.MYPLAN_APP_STORE_KEY);
    const play = read(android);
    assert(apple.key_id && apple.key && play.client_email && play.private_key);
    return { ios: apple, android: resolve(android) };
  } catch {
    throw Error("Check the App Store Connect and Google Play credentials");
  }
}

export async function submit(
  ids,
  candidate,
  state,
  save,
  {
    run = eas,
    download = archive,
    upload = uploadBuild,
    send = fastlane,
    appStore,
    playStore,
    releaseNotes = read(new URL("../store/release-notes.json", import.meta.url)),
    env = process.env,
  } = {},
) {
  const { version, ...notes } = releaseNotes;
  assert.equal(version, candidate.identity.version, "Write store/release-notes.json for this version first");
  const dir = mkdtempSync(join(tmpdir(), "myplan-draft-"));
  const commands = {};
  const numbers = {};
  const team = env.MYPLAN_STORE_CONFIG && dirname(resolve(env.MYPLAN_STORE_CONFIG));
  try {
    // The iOS upload asks Apple first, so only Google Play needs a look before a retry.
    assert(state.submitting?.platform !== "android", "Check the unconfirmed submission before retrying");
    const keys = storeKeys(env);
    const apple = appStore ?? appStoreClient(keys.ios);
    state.submitted ??= {};
    for (const p of phones) {
      const build = resolveBuild(ids[p], p, candidate, "production", run);
      assert.equal(build.commit, candidate.identity.commit, "Use builds from this verified commit");
      numbers[p] = build.number;
      if (state.submitted[p]) {
        assert.equal(state.submitted[p], build.id);
        continue;
      }
      const file = join(dir, p === "ios" ? "myPlan.ipa" : "myPlan.aab");
      if (build.file) {
        copyFileSync(build.file, file);
        assert.equal(digest(file), build.id);
      } else await download(build.row, p, file);
      commands[p] = { id: build.id, file };
    }
    for (const p of phones) {
      if (!commands[p]) continue;
      state.submitting = { platform: p, id: commands[p].id };
      save();
      if (p === "ios") await upload(commands[p].file, { version, build: numbers[p] }, apple);
      else send(playArgs(commands[p].file, keys[p]), team);
      state.submitted[p] = commands[p].id;
      delete state.submitting;
      save();
    }
    await toProduction(
      { version, build: numbers.android, notes },
      playStore ?? (await playClient(read(keys.android))),
    );
    // Apple can hold this back, for example while it reviews an earlier version. The build is
    // uploaded, so Web and the updates go on.
    try {
      await sendToReview({ version, build: numbers.ios, notes }, apple);
      delete state.review;
    } catch (error) {
      state.review = error.message;
    }
    save();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
