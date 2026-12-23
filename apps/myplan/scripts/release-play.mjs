import assert from "node:assert/strict";
import { sign } from "node:crypto";
import { application } from "./release-eas.mjs";

const api = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications";
const account = "https://oauth2.googleapis.com/token";

export async function playClient({ client_email, private_key }) {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const now = Math.floor(Date.now() / 1000);
  const scope = "https://www.googleapis.com/auth/androidpublisher";
  const claims = encode({ iss: client_email, scope, aud: account, iat: now - 30, exp: now + 900 });
  const content = `${encode({ alg: "RS256", typ: "JWT" })}.${claims}`;
  const assertion = `${content}.${sign("sha256", Buffer.from(content), private_key).toString("base64url")}`;
  const call = async (url, options, what) => {
    const response = await fetch(url, { redirect: "error", signal: AbortSignal.timeout(60000), ...options });
    if (!response.ok) {
      const reason = (await response.json().catch(() => ({}))).error?.message ?? "";
      throw Error(`Google Play: ${what} returned ${response.status}. ${reason}`);
    }
    return response.status === 204 ? undefined : response.json();
  };
  const grant_type = "urn:ietf:params:oauth:grant-type:jwt-bearer";
  const body = new URLSearchParams({ grant_type, assertion });
  const { access_token } = await call(account, { method: "POST", body }, "sign-in");
  const headers = { Authorization: `Bearer ${access_token}`, "Content-Type": "application/json" };
  return (path, method = "GET", data) =>
    call(
      `${api}/${application}/edits${path}`,
      { method, headers, body: data && JSON.stringify(data) },
      `${method} edits`,
    );
}

// Give everyone the bundle that Fastlane uploaded. An edit changes nothing until its commit.
export async function toProduction({ version, build, notes }, request) {
  const { id } = await request("", "POST", {});
  const track = `/${id}/tracks/production`;
  const live = (await request(track)).releases ?? [];
  if (live.some((row) => row.status === "completed" && row.versionCodes?.includes(build)))
    return request(`/${id}`, "DELETE");
  assert(
    live.every((row) => (row.versionCodes ?? []).every((code) => Number(code) < Number(build))),
    "Google Play has a newer build in production",
  );
  const releaseNotes = Object.entries(notes).map(([language, text]) => ({ language, text }));
  const release = { name: `${version} (${build})`, versionCodes: [build], status: "completed", releaseNotes };
  await request(track, "PUT", { track: "production", releases: [release] });
  await request(`/${id}:commit`, "POST");
}
