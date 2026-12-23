import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { mkdirSync, mkdtempSync, realpathSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { authorize, checkConfig, checkReport, newNative, operate } from "../scripts/release.mjs";
import { sendToReview, uploadBuild } from "../scripts/release-apple.mjs";
import {
  application,
  channels,
  expoAccess,
  inspect,
  installations,
  verifyBuild,
  verifyUpdates,
} from "../scripts/release-eas.mjs";
import { toProduction } from "../scripts/release-play.mjs";
import { submit } from "../scripts/release-stores.mjs";
import { exchange, installed, site } from "../scripts/release-web.mjs";
import { combined, expectedJourney, identity, read, sha, targets, tree } from "../scripts/report.mjs";
import { phones } from "../scripts/runtime.mjs";

const both = (fn) => Object.fromEntries(phones.map((p) => [p, fn(p)]));
const id = identity();
const runtimes = both((p) => sha(p).slice(0, 40));
const settings = { project: randomUUID(), local: false };
const candidate = {
  identity: id,
  ...settings,
  runtimes,
  message: `myPlan test ${id.commit}`,
  bundles: both((p) => ({ hash: sha(`js-${p}`), assets: [sha("icon")] })),
};
function temp(t) {
  const base = realpathSync(mkdtempSync(join(tmpdir(), "myplan-verify-")));
  t.after(() => rmSync(base, { recursive: true, force: true }));
  return base;
}

test("One incomplete or mismatched target holds the entire product", () => {
  const evidence = Object.fromEntries(
    [...read("tests/service.json").journey, "pdf-share", "incoming", "templates", "bahasa"].map((name) => [
      name,
      sha(name),
    ]),
  );
  const reports = Object.fromEntries(
    targets.map((target) => [
      target,
      {
        target,
        identity: id,
        journey: expectedJourney(),
        runtimes,
        fixture: sha("fixture"),
        evidence,
        ...(target === "web"
          ? {
              boothEvidence: evidence,
              webConfig: settings,
              components: 1,
              booth: 1,
              browser: 1,
              web: sha("web"),
              baseline: sha("baseline"),
            }
          : {
              measurements: [
                "OTA baseline radius 8.1 expected 8",
                "OTA rollback radius 12.1 expected 12",
                "OTA active radius 12.1 expected 12",
              ],
            }),
      },
    ]),
  );
  const report = combined(reports, id);
  assert.equal(checkReport(reports.web, id, settings), reports.web);
  assert.throws(() => checkReport(reports.web, id, { ...settings, project: null }));
  for (const breakOne of [
    (r) => delete r.android,
    (r) => {
      r.android.identity = { ...id, commit: "different" };
    },
    (r) => {
      r.web.webConfig.local = true;
    },
    (r) => {
      r.web.baseline = r.web.web;
    },
    (r) => {
      r.web.booth = 0;
    },
    (r) => {
      r.ios.measurements[2] = "OTA active radius 8.1 expected 12";
    },
    (r) => {
      r.ios.fixture = sha("different");
    },
    (r) => {
      r.android.evidence = { ...r.android.evidence, "drive-available": "" };
    },
    (r) => {
      r.ios.journey.receipts[0].digest = sha("wrong");
    },
    (r) => {
      r.web.journey.features.pop();
    },
  ]) {
    const copy = structuredClone(report);
    breakOne(copy.reports);
    assert.throws(() => combined(copy.reports, id));
  }
});

function build(p, profile) {
  return {
    id: randomUUID(),
    app: { id: candidate.project },
    appIdentifier: application,
    platform: p.toUpperCase(),
    appBuildVersion: "5",
    distribution: profile === "preview" ? "INTERNAL" : "STORE",
    buildProfile: profile,
    gitCommitHash: id.commit,
    status: "FINISHED",
    updateChannel: { name: `myplan-${profile}` },
    appVersion: id.version,
    runtime: { version: runtimes[p] },
  };
}
test("Unlinked, local, simulator, wrong project and incompatible native builds fail closed", () => {
  const config = {
    name: "myPlan",
    web: { name: "myPlan: Worship & Service", shortName: "myPlan" },
    slug: "myplan",
    scheme: "myplan",
    version: id.version,
    ios: { bundleIdentifier: application },
    android: { package: application },
    runtimeVersion: { policy: "fingerprint" },
    extra: { origin: site, eas: { projectId: candidate.project } },
    updates: {
      url: `https://u.expo.dev/${candidate.project}`,
      checkAutomatically: "ON_ERROR_RECOVERY",
      fallbackToCacheTimeout: 0,
    },
  };
  checkConfig(config, id.version, candidate.project);
  assert.throws(() => checkConfig({ ...config, name: config.web.name }, id.version, candidate.project));
  assert.throws(() => checkConfig({ ...config, scheme: "myplan-test" }, id.version, candidate.project));
  assert.throws(() => authorize(id.commit, { ...candidate, project: null }, "test"));
  assert.throws(() => authorize("wrong", candidate, "test"));
  assert.throws(() => authorize(id.commit, candidate));
  for (const p of phones) {
    const row = build(p, "production");
    assert.equal(verifyBuild(row, p, candidate, "production"), row.id);
    for (const bad of [
      { app: { id: randomUUID() } },
      { status: "CANCELED" },
      { distribution: "INTERNAL" },
      { isForIosSimulator: true },
      { runtime: { version: "previous" } },
      { platform: "web" },
      { updateChannel: { name: "myplan-preview" } },
    ]) {
      assert.throws(() => verifyBuild({ ...row, ...bad }, p, candidate, "production"));
    }
  }
});

function update(p, revision = candidate) {
  const asset = (hex) => ({ fileSHA256: Buffer.from(hex, "hex").toString("base64url") });
  const b = revision.bundles[p];
  const config = { version: id.version, extra: { origin: site, eas: { projectId: candidate.project } } };
  return {
    platform: p,
    runtime: { version: runtimes[p] },
    message: revision.message,
    gitCommitHash: id.commit,
    id: randomUUID(),
    group: randomUUID(),
    environment: "production",
    isGitWorkingTreeDirty: false,
    manifestFragment: JSON.stringify({
      launchAsset: asset(b.hash),
      assets: b.assets.map(asset),
      extra: { expoClient: config },
    }),
  };
}

function response(name, rows) {
  return {
    name,
    isPaused: false,
    branchMapping: JSON.stringify({ data: [{ branchId: "one", branchMappingLogic: "true" }] }),
    updateBranches: [{ id: "one", name, ...both((p) => (rows[p] ? [[rows[p]]] : [])) }],
  };
}
test("Check every runtime and every byte, including branch mapping and rollouts", async () => {
  const rows = both((p) => update(p));
  const readBack = async ({ name, ios, android }) => {
    assert.deepEqual(ios, { platform: "IOS", runtimeVersions: [runtimes.ios] });
    assert.deepEqual(android, { platform: "ANDROID", runtimeVersions: [runtimes.android] });
    return response(name, rows);
  };
  const ok = await inspect("production", candidate, readBack);
  assert.deepEqual(
    verifyUpdates(ok, candidate),
    both((p) => rows[p].id),
  );
  for (const invalid of [{ isPaused: true }, { branchMapping: '{"data":[]}' }, { updateBranches: [] }]) {
    await assert.rejects(() =>
      inspect("production", candidate, (v) => ({ ...response(v.name, rows), ...invalid })),
    );
  }
  rows.android.rolloutPercentage = 12;
  await assert.rejects(() => inspect("production", candidate, readBack));
  rows.android = update("android");
  for (const invalid of [
    { bundle: { ...ok.ios.bundle, assets: [] } },
    { message: "old" },
    { dirty: true },
    { commit: "wrong" },
    { embedded: true },
    { origin: "http://127.0.0.1" },
  ]) {
    assert.throws(() => verifyUpdates({ ...ok, ios: { ...ok.ios, ...invalid } }, candidate));
  }
});

function rehearsal(t) {
  const base = temp(t);
  const link = join(base, "live", "current");
  function stage(folder, commit) {
    const dir = join(base, folder, commit);
    const web = join(dir, "web");
    mkdirSync(web, { recursive: true });
    writeFileSync(join(web, "index.html"), commit);
    writeFileSync(join(dir, "manifest.json"), JSON.stringify({ identity: { commit }, web: tree(web) }));
    return { dir, root: web, hash: tree(web) };
  }
  const previous = stage("live/releases", "1".repeat(40));
  const kit = stage("kits", id.commit);
  const next = { ...kit, root: join(base, "live/releases", id.commit, "web") };
  symlinkSync(previous.root, link);
  const native = (fields = {}) =>
    writeFileSync(
      join(base, "kits", "store.json"),
      JSON.stringify(both((p) => ({ version: id.version, runtime: runtimes[p], ...fields[p] }))),
    );
  native();
  const state = {};
  const commands = [];
  const prior = update("ios", { message: "old", bundles: { ios: { hash: sha("old"), assets: [] } } });
  const live = { ios: prior };
  const ops = {
    link,
    readChannel: ({ name }) => response(name, live),
    checkPair: async (dir, release, active) => {
      assert.equal(dir, kit.dir);
      assert.equal(release.web, next.hash);
      assert.deepEqual(active, { root: previous.root, hash: previous.hash });
    },
    checkSite: async (web) => assert.equal(realpathSync(link), web.root),
    run: (command, ...args) => {
      const arg = (key) => args[args.indexOf(key) + 1];
      commands.push(command);
      if (command === "update") {
        assert.equal(arg("--branch"), channels.production);
        assert.equal(arg("--platform"), "all");
        assert.equal(arg("--environment"), "production");
        assert(args.includes("--skip-bundler"));
        assert.equal(arg("--input-dir"), join(kit.dir, "ota"));
        Object.assign(
          live,
          both((p) => update(p)),
        );
        throw Error("Response lost after accepting both updates");
      }
      if (command === "update:republish") {
        assert.equal(arg("--platform"), "ios");
        assert.equal(arg("--group"), prior.group);
        live.ios = { ...prior, id: randomUUID(), message: arg("--message") };
      } else if (command === "update:roll-back-to-embedded") {
        assert.equal(arg("--runtime-version"), runtimes.android);
        live.android = { ...update("android"), message: arg("--message"), isRollBackToEmbedded: true };
      } else throw Error(command);
    },
  };
  const product = { ...candidate, web: next.hash };
  const phase = (command) => operate(command, kit.dir, product, state, () => {}, ops);
  return { phase, link, next, previous, state, commands, ops, live, native };
}

test("A lost reply is reconciled, then rollback restores Web, one old update and one embedded build", async (t) => {
  const { phase, link, next, previous, commands, state } = rehearsal(t);
  await phase("promote");
  assert.equal(realpathSync(link), next.root);
  await phase("promote");
  await phase("verify");
  assert.throws(() => exchange(link, previous, next));
  await phase("rollback");
  await phase("rollback");
  assert.equal(realpathSync(link), previous.root);
  assert.equal(state.live, undefined);
  assert.deepEqual(commands, ["update", "update:republish", "update:roll-back-to-embedded"]);
  writeFileSync(join(next.root, "index.html"), "changed");
  assert.throws(() => exchange(link, previous, next));
});

test("A failed website probe restores both channels and the site by itself", async (t) => {
  const { phase, link, next, previous, ops, state, commands } = rehearsal(t);
  ops.checkSite = async ({ root }) => assert.notEqual(root, next.root, "Missing Web asset");
  await assert.rejects(phase("promote"), /Missing Web asset/);
  assert.equal(state.rolledBack, true);
  assert.equal(realpathSync(link), previous.root);
  assert.deepEqual(commands, ["update", "update:republish", "update:roll-back-to-embedded"]);
});

test("A failed rehearsal of the installed Web version holds every public write", async (t) => {
  const { phase, link, previous, commands, ops, state } = rehearsal(t);
  ops.checkPair = async () => {
    throw Error("Cannot restore the installed release");
  };
  await assert.rejects(phase("promote"), /Cannot restore/);
  assert.equal(realpathSync(link), previous.root);
  assert.deepEqual(commands, []);
  assert.equal(state.previous, undefined);
});

test("An update waits until a build with its runtime went to both stores", async (t) => {
  const { phase, link, previous, commands, native } = rehearsal(t);
  assert.deepEqual(Object.keys(read("eas.json").build).sort(), ["base", "production"]);
  native({ android: { runtime: "older" } });
  await assert.rejects(phase("promote"), /new native build to the store first: android$/);
  assert.equal(realpathSync(link), previous.root);
  assert.deepEqual(commands, []);
  assert.deepEqual(newNative({}, candidate), phones);
  native();
  await phase("promote");
  assert.notEqual(realpathSync(link), previous.root);
});

test("The Expo session of this server replaces a separate token", (t) => {
  const file = join(temp(t), "state.json");
  assert.equal(expoAccess({}, file), undefined);
  writeFileSync(file, JSON.stringify({ auth: { sessionSecret: "session" } }));
  assert.deepEqual(expoAccess({}, file), { "expo-session": "session" });
  assert.deepEqual(expoAccess({ EXPO_TOKEN: "token" }, file), { Authorization: "Bearer token" });
});

const releaseNotes = { version: id.version, id: "Catatan", "en-US": "Notes" };
const { version: _, ...notes } = releaseNotes;

// App Store Connect keeps one open version and one review request.
function appStore(...rows) {
  const versions = rows.map(([versionString, appVersionState, more], i) => ({
    id: `version-${i}`,
    attributes: { versionString, appVersionState, platform: "IOS", ...more },
  }));
  const open = () => versions.find((row) => row.attributes.appVersionState !== "READY_FOR_DISTRIBUTION");
  const texts = ["id", "en-US"].map((locale) => ({ id: locale, attributes: { locale } }));
  const writes = [];
  let items = [];
  let early = true;
  const request = async (path, method = "GET", data) => {
    if (method !== "GET") writes.push(`${method} ${path}`);
    if (path === "apps/6847911756?fields[apps]=bundleId") return { attributes: { bundleId: application } };
    if (path.startsWith("apps/6847911756/appStoreVersions?")) return structuredClone(versions);
    if (path.startsWith("builds?")) {
      assert(path.includes(`[preReleaseVersion.version]=${id.version}&filter[version]=5`));
      return [{ id: "build-5" }];
    }
    if (path.startsWith("reviewSubmissions?"))
      return path.endsWith("=WAITING_FOR_REVIEW") &&
        open()?.attributes.appVersionState === "WAITING_FOR_REVIEW"
        ? [{ id: "earlier" }]
        : [];
    if (path === "reviewSubmissions/earlier") {
      assert.deepEqual(data.attributes, { canceled: true });
      open().attributes.appVersionState = "DEVELOPER_REJECTED";
    } else if (path === "reviewSubmissions") return { id: "request" };
    else if (path === "reviewSubmissions/request/items") return items;
    else if (path === "reviewSubmissionItems") items = [data];
    else if (path === "reviewSubmissions/request") {
      assert.deepEqual(data.attributes, { submitted: true });
      assert.equal(items[0].relationships.appStoreVersion.data.id, open().id);
      assert.equal(open().build, "build-5");
      if (early) {
        early = false;
        throw Error("Apple does not know the build yet");
      }
      open().attributes.appVersionState = "WAITING_FOR_REVIEW";
    } else if (path === "appStoreVersions") {
      versions.unshift({
        id: "created",
        attributes: { appVersionState: "PREPARE_FOR_SUBMISSION", ...data.attributes },
      });
      return versions[0];
    } else if (path.endsWith("/relationships/build")) open().build = data.id;
    else if (path.endsWith("/appStoreVersionLocalizations")) return texts;
    else if (path.startsWith("appStoreVersionLocalizations/"))
      Object.assign(texts.find((row) => row.id === data.id).attributes, data.attributes);
    else if (path === `appStoreVersions/${open()?.id}`) Object.assign(open().attributes, data.attributes);
    else assert.fail(`${method} ${path}`);
  };
  return { request, writes, open, texts };
}

// Google Play keeps every change in an edit until its commit.
function playStore(...releases) {
  let live = releases;
  let draft;
  const request = async (path, method = "GET", data) => {
    if (path === "") return { id: "edit" };
    if (path === "/edit" && method === "DELETE") return;
    if (path === "/edit:commit") live = draft;
    else if (method === "PUT") draft = data.releases;
    else return { releases: live };
  };
  return { request, live: () => live };
}

test("A new iOS version takes the place of one that waits, and goes to review with its own build", async () => {
  const target = { version: id.version, build: "5", notes };
  const wait = async () => {};
  const waiting = appStore(["0.9.0", "WAITING_FOR_REVIEW", { releaseType: "MANUAL" }]);
  await sendToReview(target, waiting.request, { wait });
  assert.deepEqual(waiting.open().attributes, {
    versionString: id.version,
    appVersionState: "WAITING_FOR_REVIEW",
    platform: "IOS",
    releaseType: "AFTER_APPROVAL",
  });
  // The first version of an app cannot have release notes.
  assert.deepEqual(waiting.texts[0].attributes, { locale: "id" });
  waiting.writes.length = 0;
  await sendToReview(target, waiting.request, { wait });
  assert.deepEqual(waiting.writes, []);

  const later = appStore(["0.9.0", "READY_FOR_DISTRIBUTION"]);
  await sendToReview(target, later.request, { wait });
  assert.equal(later.open().attributes.versionString, id.version);
  assert.deepEqual(
    later.texts.map((row) => row.attributes.whatsNew),
    ["Catatan", "Notes"],
  );
  for (const row of [
    ["0.9.0", "IN_REVIEW"],
    ["0.9.0", "DEVELOPER_REJECTED", { earliestReleaseDate: "2030-10-01T00:00:00Z" }],
  ]) {
    const held = appStore(row);
    await assert.rejects(sendToReview(target, held.request, { wait }));
    assert.deepEqual(held.writes, []);
  }
});

test("Google Play gives a new build to everyone once, and never goes back to an older one", async () => {
  const play = playStore({ status: "completed", versionCodes: ["4"] });
  const target = { version: id.version, build: "5", notes };
  await toProduction(target, play.request);
  const released = play.live();
  assert.deepEqual(released, [
    {
      name: `${id.version} (5)`,
      versionCodes: ["5"],
      status: "completed",
      releaseNotes: [
        { language: "id", text: "Catatan" },
        { language: "en-US", text: "Notes" },
      ],
    },
  ]);
  await toProduction(target, play.request);
  assert.equal(play.live(), released);
  await assert.rejects(toProduction({ ...target, build: "3" }, play.request), /newer build/);
});

test("The iOS archive goes to Apple in parts, and only once for each build", async (t) => {
  const file = join(temp(t), "myPlan.ipa");
  writeFileSync(file, "signed archive");
  const target = { version: id.version, build: "7" };
  const row = (id, state, cfBundleVersion = "7") => ({
    id,
    attributes: {
      cfBundleShortVersionString: target.version,
      cfBundleVersion,
      state: { state },
    },
  });
  let rows = [row("reserved", "AWAITING_UPLOAD"), row("older", "AWAITING_UPLOAD", "6")];
  let result = "COMPLETE";
  const calls = [],
    parts = [];
  const request = async (path, method = "GET", data) => {
    if (method !== "GET") calls.push(`${method} ${path}`);
    if (path === "apps/6847911756/buildUploads?limit=20") return rows;
    if (path === "buildUploads") {
      assert.deepEqual(data.attributes, {
        cfBundleShortVersionString: target.version,
        cfBundleVersion: "7",
        platform: "IOS",
      });
      rows = [row("upload", "PROCESSING")];
      return rows[0];
    }
    if (path === "buildUploadFiles") {
      assert.equal(data.attributes.fileSize, 14);
      const part = (offset, length) => ({
        url: `https://apple.test/${offset}`,
        method: "PUT",
        offset,
        length,
        requestHeaders: [{ name: "X-Part", value: String(offset) }],
      });
      return { id: "file", attributes: { uploadOperations: [part(0, 7), part(7, 7)] } };
    }
    if (method === "GET") return row("upload", result);
    if (method === "PATCH") assert.equal(data.attributes.sourceFileChecksums.file.algorithm, "MD5");
  };
  const put = async (url, { headers, body }) => {
    parts.push([url, headers["X-Part"], String(body)]);
    return { ok: parts.length !== 1 };
  };
  const send = () => uploadBuild(file, target, request, { put, wait: async () => {} });
  await assert.rejects(send(), /every part/);
  assert.deepEqual(calls, ["DELETE buildUploads/reserved", "POST buildUploads", "POST buildUploadFiles"]);
  rows = [row("lost", "AWAITING_UPLOAD")];
  parts.length = 1;
  calls.length = 0;
  await send();
  assert.deepEqual(parts.slice(1), [
    ["https://apple.test/0", "0", "signed "],
    ["https://apple.test/7", "7", "archive"],
  ]);
  assert.deepEqual(calls, [
    "DELETE buildUploads/lost",
    "POST buildUploads",
    "POST buildUploadFiles",
    "PATCH buildUploadFiles/file",
  ]);
  calls.length = 0;
  await send();
  result = "FAILED";
  await assert.rejects(send(), /refused/);
  assert.deepEqual(calls, []);
});

test("The stores get two verified archives, only as drafts, and never a confirmed upload again", async (t) => {
  const dir = temp(t);
  const state = {},
    events = [];
  const builds = both((p) => build(p, "production"));
  const key = join(dir, "keys.json");
  writeFileSync(
    key,
    JSON.stringify({ key_id: "fake", key: "fake", client_email: "fake", private_key: "fake" }),
  );
  const uploads = [];
  const apple = appStore(["0.9.0", "IN_REVIEW"]);
  const play = playStore();
  const ops = {
    appStore: apple.request,
    playStore: play.request,
    releaseNotes,
    env: { MYPLAN_APP_STORE_KEY: key, MYPLAN_PLAY_KEY: key },
    run: (_, rowId) => Object.values(builds).find((row) => row.id === rowId),
    download: async (_, platform) => events.push(platform),
    upload: (_file, target) => uploads.push(target),
    send: (args) => uploads.push(args),
  };
  ops.env.MYPLAN_STORE_BUILDS = JSON.stringify(both((p) => builds[p].id));
  const kit = join(dir, "kit");
  mkdirSync(kit);
  const upload = () => operate("submit", kit, candidate, state, () => {}, ops);
  builds.android.gitCommitHash = "stale";
  await assert.rejects(upload(), /verified commit/);
  assert.equal(uploads.length, 0);
  assert.deepEqual(apple.writes, []);
  builds.android.gitCommitHash = id.commit;
  await assert.rejects(
    operate("submit", kit, candidate, state, () => {}, {
      ...ops,
      releaseNotes: { ...releaseNotes, version: "0.9.0" },
    }),
    /release-notes/,
  );
  assert.equal(uploads.length, 0);
  // Both uploads stand while Apple reviews an earlier version. Web must not wait for it.
  assert.match((await upload()).review, /reviews 0.9.0 now/);
  assert.deepEqual(play.live()[0].versionCodes, ["5"]);
  assert.deepEqual(newNative(read(join(dir, "store.json")), candidate), []);
  apple.open().attributes.appVersionState = "REJECTED";
  assert.equal((await upload()).review, undefined);
  assert.equal(uploads.length, 2);
  assert.equal(apple.open().attributes.appVersionState, "WAITING_FOR_REVIEW");
  assert.deepEqual(uploads[0], { version: id.version, build: "5" });
  assert(uploads[1].includes("internal") && uploads[1].includes("draft"));
  assert.deepEqual(events.slice(-2), phones);
});

test("A team credential profile cannot override myPlan's application IDs", async (t) => {
  const dir = temp(t),
    config = join(dir, "team.json");
  writeFileSync(join(dir, "appstore.p8"), "fixture");
  writeFileSync(join(dir, "play.json"), JSON.stringify({ client_email: "fixture", private_key: "fixture" }));
  writeFileSync(
    config,
    JSON.stringify({
      submit: {
        production: {
          ios: {
            ascApiKeyPath: "appstore.p8",
            ascApiKeyId: "kid",
            ascApiKeyIssuerId: "issuer",
            ascAppId: "different-app",
          },
          android: { serviceAccountKeyPath: "play.json", track: "production" },
        },
      },
    }),
  );
  const builds = both((p) => build(p, "production"));
  const state = {};
  const send = (args) => {
    assert(args.includes(application));
    assert(args.includes("internal") && args.includes("draft"));
    assert.equal(args[args.indexOf("--json_key") + 1], join(dir, "play.json"));
    throw Error("upload interrupted");
  };
  const upload = () =>
    submit(
      both((p) => builds[p].id),
      candidate,
      state,
      () => {},
      {
        run: (_, id) => Object.values(builds).find((row) => row.id === id),
        env: { MYPLAN_STORE_CONFIG: config },
        download: async () => {},
        upload: async () => {},
        send,
        releaseNotes,
      },
    );
  await assert.rejects(upload(), /upload interrupted/);
  // Google Play may hold the archive already. A person looks before the next attempt.
  await assert.rejects(upload(), /unconfirmed submission/);
});

test("Verify every file in the installed Web release before swapping an open editor", (t) => {
  const dir = temp(t),
    commit = "2".repeat(40),
    prior = join(dir, commit),
    root = join(prior, "web"),
    link = join(dir, "current");
  mkdirSync(join(root, "assets"), { recursive: true });
  writeFileSync(join(root, "index.html"), "old");
  const old = join(root, "assets", "previous.js");
  writeFileSync(old, "retained");
  const hash = tree(root);
  writeFileSync(join(prior, "manifest.json"), JSON.stringify({ identity: { commit }, web: hash }));
  symlinkSync(root, link, "dir");
  assert.throws(() => installed(link, prior));
  assert.deepEqual(installed(link, dir), { root, hash });
  writeFileSync(old, "different");
  assert.throws(() => installed(link, dir), /Installed Web build has changed/);
});

test("A local Xcode and server build pair is pinned to the signed bytes and the same store commit", async (t) => {
  const directory = temp(t);
  const files = both((platform) =>
    join(directory, `myPlan-${id.commit}.${platform === "ios" ? "ipa" : "aab"}`),
  );
  const sign = (platform, overrides = {}) => {
    writeFileSync(files[platform], platform);
    writeFileSync(
      `${files[platform]}.json`,
      JSON.stringify({
        application,
        project: settings.project,
        platform,
        commit: id.commit,
        version: id.version,
        channel: channels.production,
        runtime: runtimes[platform],
        build: "5",
        sha256: sha(platform),
        ...overrides,
      }),
    );
  };
  const key = join(directory, "test.json");
  writeFileSync(
    key,
    JSON.stringify({ key_id: "test", key: "test", client_email: "test", private_key: "test" }),
  );
  const sent = [],
    state = {};
  const noRemote = () => assert.fail("Local builds do not have EAS build IDs");
  const apple = appStore([id.version, "WAITING_FOR_REVIEW"]);
  const play = playStore();
  const send = (version = candidate) =>
    submit(files, version, state, () => {}, {
      appStore: apple.request,
      playStore: play.request,
      releaseNotes,
      run: noRemote,
      download: noRemote,
      env: { MYPLAN_APP_STORE_KEY: key, MYPLAN_PLAY_KEY: key },
      upload: () => sent.push("apple"),
      send: (args) => sent.push(args[0]),
    });
  sign("ios");
  for (const bad of [
    { application: "org.gkbj.myplan.test" },
    { project: randomUUID() },
    { platform: "ios" },
    { runtime: "outdated" },
    { channel: "myplan-preview" },
    { commit: "b".repeat(40) },
  ]) {
    sign("android", bad);
    await assert.rejects(send());
  }
  sign("android");
  writeFileSync(files.android, "modified");
  await assert.rejects(send(), /signed archive changed/);
  sign("android");
  const next = { ...candidate, identity: { ...id, commit: "f".repeat(40) } };
  assert.deepEqual(
    installations(files, next, "production", noRemote),
    both((p) => sha(p)),
  );
  assert.throws(() => installations(files, next, "preview", noRemote));
  await assert.rejects(send(next), /verified commit/);
  assert.equal(sent.length, 0);
  await send();
  await send();
  assert.deepEqual(sent, ["apple", "supply"]);
  assert.deepEqual(apple.writes, []);
});
