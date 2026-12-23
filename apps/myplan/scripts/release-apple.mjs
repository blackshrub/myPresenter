import assert from "node:assert/strict";
import { createHash, sign } from "node:crypto";
import { readFileSync } from "node:fs";
import { setTimeout as delay } from "node:timers/promises";
import { application } from "./release-eas.mjs";

const appId = "6847911756";
const type = "appStoreVersions";
const releaseType = "AFTER_APPROVAL";

// Sign each request, because an upload can outlast one token. Never forward a token on a redirect.
export function appStoreClient({ key_id, issuer_id, key, is_key_content_base64 }) {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const header = encode({ alg: "ES256", kid: key_id, typ: "JWT" });
  const issuer = issuer_id ? { iss: issuer_id } : { sub: "user" };
  const token = () => {
    const now = Math.floor(Date.now() / 1000);
    const claims = encode({ ...issuer, iat: now - 30, exp: now + 300, aud: "appstoreconnect-v1" });
    const content = `${header}.${claims}`;
    const signature = sign("sha256", Buffer.from(content), {
      key: is_key_content_base64 ? Buffer.from(key, "base64") : key,
      dsaEncoding: "ieee-p1363",
    });
    return `${content}.${signature.toString("base64url")}`;
  };
  return async (path, method = "GET", data) => {
    const response = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, {
      method,
      headers: {
        Authorization: `Bearer ${token()}`,
        "Content-Type": "application/json",
      },
      body: data && JSON.stringify({ data }),
      redirect: "error",
      signal: AbortSignal.timeout(30000),
    });
    if (!response.ok) {
      const reason = (await response.json().catch(() => ({}))).errors?.[0]?.detail ?? "";
      throw Error(
        `App Store Connect: ${method} ${path.split("?")[0]} returned ${response.status}. ${reason}`,
      );
    }
    return response.status === 204 ? undefined : (await response.json()).data;
  };
}

// Apple's build upload API, as myPastoral uses it. Fastlane's pilot only uploads from a Mac.
// Apple is asked first, so a lost reply never sends the same build twice.
export async function uploadBuild(file, { version, build }, request, { put = fetch, wait = delay } = {}) {
  const same = (await request(`apps/${appId}/buildUploads?limit=20`)).filter(
    ({ attributes: a }) => a.cfBundleShortVersionString === version && a.cfBundleVersion === build,
  );
  const state = (row) => row.attributes.state?.state;
  let upload = same.find((row) => ["PROCESSING", "COMPLETE"].includes(state(row)));
  if (!upload) {
    // Apple can hold an empty record for this number since the Mac build. Remove it first.
    for (const row of same)
      if (state(row) === "AWAITING_UPLOAD") await request(`buildUploads/${row.id}`, "DELETE");
    upload = await request("buildUploads", "POST", {
      type: "buildUploads",
      attributes: { cfBundleShortVersionString: version, cfBundleVersion: build, platform: "IOS" },
      relationships: { app: { data: { type: "apps", id: appId } } },
    });
    const bytes = readFileSync(file);
    const { id, attributes } = await request("buildUploadFiles", "POST", {
      type: "buildUploadFiles",
      attributes: {
        assetType: "ASSET",
        fileName: "myPlan.ipa",
        fileSize: bytes.length,
        uti: "com.apple.ipa",
      },
      relationships: { buildUpload: { data: { type: "buildUploads", id: upload.id } } },
    });
    for (const part of attributes.uploadOperations) {
      const reply = await put(part.url, {
        method: part.method,
        headers: Object.fromEntries(part.requestHeaders.map(({ name, value }) => [name, value])),
        body: bytes.subarray(part.offset, part.offset + part.length),
        redirect: "error",
        signal: AbortSignal.timeout(300000),
      });
      assert(reply.ok, "Apple did not take every part of the iOS archive");
    }
    const hash = createHash("md5").update(bytes).digest("hex");
    await request(`buildUploadFiles/${id}`, "PATCH", {
      type: "buildUploadFiles",
      id,
      attributes: { uploaded: true, sourceFileChecksums: { file: { hash, algorithm: "MD5" } } },
    });
  }
  for (let turn = 0; turn < 90; turn++) {
    const now = state(await request(`buildUploads/${upload.id}`));
    if (now === "COMPLETE") return;
    assert.notEqual(now, "FAILED", "Apple refused the iOS archive. See App Store Connect");
    await wait(10000);
  }
  throw Error("Apple still checks the iOS archive. Run the same command again later");
}

const editable = [
  "PREPARE_FOR_SUBMISSION",
  "DEVELOPER_REJECTED",
  "REJECTED",
  "METADATA_REJECTED",
  "INVALID_BINARY",
];
const released = ["READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_VERSION", "REMOVED_FROM_SALE"];

// Send the uploaded build to App Review. Apple publishes it after approval. Apple takes one version
// at a time, so an older version that still waits gives its place and its page to this one.
export async function sendToReview({ version, build, notes }, request, { wait = delay } = {}) {
  const app = await request(`apps/${appId}?fields[apps]=bundleId`);
  assert.equal(app.attributes.bundleId, application);
  const state = (row) => row.attributes.appVersionState;
  const versions = () => request(`apps/${appId}/appStoreVersions?filter[platform]=IOS&limit=20`);
  const submissions = (value) =>
    request(`reviewSubmissions?filter[app]=${appId}&filter[platform]=IOS&filter[state]=${value}`);
  const until = async (look, problem) => {
    for (let turn = 0; turn < 90; turn++) {
      const found = await look();
      if (found) return found;
      await wait(10000);
    }
    throw Error(problem);
  };
  const rows = await versions();
  const current = rows.find((row) => row.attributes.versionString === version);
  if (current && !editable.includes(state(current))) return;

  let page = rows.find((row) => !released.includes(state(row)));
  if (page && state(page) === "WAITING_FOR_REVIEW") {
    for (const { id } of await submissions("WAITING_FOR_REVIEW"))
      await request(`reviewSubmissions/${id}`, "PATCH", {
        type: "reviewSubmissions",
        id,
        attributes: { canceled: true },
      });
    page = await until(
      async () => (await versions()).find((row) => row.id === page.id && editable.includes(state(row))),
      "Apple did not give the earlier version back",
    );
  }
  const attributes = { versionString: version, releaseType };
  if (!page)
    page = await request(type, "POST", {
      type,
      attributes: { platform: "IOS", ...attributes },
      relationships: { app: { data: { type: "apps", id: appId } } },
    });
  else {
    const { versionString, earliestReleaseDate } = page.attributes;
    assert(editable.includes(state(page)), `Apple reviews ${versionString} now`);
    assert(!earliestReleaseDate, "Check the scheduled App Store release");
    await request(`${type}/${page.id}`, "PATCH", { type, id: page.id, attributes });
  }
  // The first version of an app has no "What's New" text.
  if (rows.some((row) => released.includes(state(row))))
    for (const { id, attributes } of await request(`${type}/${page.id}/appStoreVersionLocalizations`)) {
      const whatsNew = notes[attributes.locale];
      assert(whatsNew, `No release notes for ${attributes.locale}`);
      const kind = "appStoreVersionLocalizations";
      await request(`${kind}/${id}`, "PATCH", { type: kind, id, attributes: { whatsNew } });
    }
  const query = `filter[app]=${appId}&filter[preReleaseVersion.version]=${version}&filter[version]=${build}`;
  const ready = await until(
    async () => (await request(`builds?${query}&filter[processingState]=VALID`))[0],
    "Apple still processes the build",
  );
  await request(`${type}/${page.id}/relationships/build`, "PATCH", { type: "builds", id: ready.id });

  let [submission] = await submissions("READY_FOR_REVIEW");
  submission ??= await request("reviewSubmissions", "POST", {
    type: "reviewSubmissions",
    attributes: { platform: "IOS" },
    relationships: { app: { data: { type: "apps", id: appId } } },
  });
  if (!(await request(`reviewSubmissions/${submission.id}/items`)).length)
    await request("reviewSubmissionItems", "POST", {
      type: "reviewSubmissionItems",
      relationships: {
        reviewSubmission: { data: { type: "reviewSubmissions", id: submission.id } },
        appStoreVersion: { data: { type, id: page.id } },
      },
    });
  // Apple needs a moment before it accepts a build that was attached just now.
  for (let turn = 1; ; turn++) {
    try {
      await request(`reviewSubmissions/${submission.id}`, "PATCH", {
        type: "reviewSubmissions",
        id: submission.id,
        attributes: { submitted: true },
      });
      break;
    } catch (error) {
      if (turn === 12) throw error;
      await wait(10000);
    }
  }
  await until(
    async () => (await versions()).some((row) => row.id === page.id && !editable.includes(state(row))),
    "Apple did not confirm the review request",
  );
}
