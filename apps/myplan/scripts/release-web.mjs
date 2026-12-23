import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import {
  chmodSync,
  cpSync,
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  symlinkSync,
  unlinkSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { createInterface } from "node:readline";
import { digest, sha, tree } from "./report.mjs";

export const site = "https://plan.gkbj.org";

// Only the configured link is exchanged. Both immutable trees survive a
// rollback. The live gateway pins the target of each request on its own.
export function installed(link, releaseDir) {
  assert(
    link && lstatSync(link).isSymbolicLink(),
    "Configure MP_PLAN_EXPO_DIR as the gateway's stable symlink",
  );
  const root = realpathSync(link);
  const manifest = JSON.parse(readFileSync(join(root, "..", "manifest.json"), "utf8"));
  assert.match(manifest.identity.commit, /^[0-9a-f]{40}$/);
  assert.equal(root, join(realpathSync(releaseDir), manifest.identity.commit, "web"));
  assert.equal(tree(root), manifest.web, "Installed Web build has changed");
  return { root, hash: manifest.web };
}

// The kit stays private. The gateway reads its own copy of only the Web build.
export const webReleases = (link) => join(dirname(resolve(link)), "releases");
export function stage(dir, link, { identity, web }) {
  const target = join(webReleases(link), identity.commit);
  if (!existsSync(target)) {
    mkdirSync(webReleases(link), { recursive: true });
    const temp = mkdtempSync(join(webReleases(link), ".stage-"));
    cpSync(join(dir, "web"), join(temp, "web"), { recursive: true });
    cpSync(join(dir, "manifest.json"), join(temp, "manifest.json"));
    chmodSync(temp, 0o755);
    renameSync(temp, target);
  }
  const root = realpathSync(join(target, "web"));
  assert.equal(tree(root), web, "The staged Web build differs from the prepared one");
  return { root, hash: web };
}

export function exchange(link, from, to) {
  assert(lstatSync(link).isSymbolicLink());
  assert.equal(realpathSync(link), from.root, "Web release changed during promotion");
  assert.equal(tree(from.root), from.hash);
  assert.equal(tree(to.root), to.hash);
  const temp = `${resolve(link)}.${randomUUID()}`;
  symlinkSync(to.root, temp, "dir");
  try {
    renameSync(temp, link);
  } catch (error) {
    unlinkSync(temp);
    throw error;
  }
}

// Never forward a signed-in request or follow a redirect to another host.
// Also used on a loopback gateway against both retained artifacts.
export async function probe({ root, hash }, origin = site) {
  const { hostname, protocol } = new URL(origin);
  assert(origin === site || (hostname === "127.0.0.1" && protocol === "http:"));
  assert.equal(tree(root), hash);
  async function get(path, status = 200) {
    const reply = await fetch(origin + path, {
      redirect: "error",
      cache: "no-store",
      signal: AbortSignal.timeout(15000),
    });
    assert.equal(reply.status, status, `Gateway returned ${reply.status} on ${path}`);
    return { headers: reply.headers, body: Buffer.from(await reply.arrayBuffer()) };
  }
  const html = digest(join(root, "index.html"));
  for (const path of ["/", "/?akses=superadmin", "/rundowns", "/templates", "/account", "/admin"]) {
    const { headers, body } = await get(path);
    assert.equal(sha(body), html, `Unexpected Web release on ${path}`);
    assert.match(headers.get("content-type"), /^text\/html/);
    assert.match(headers.get("cache-control"), /no-cache|no-store/);
    assert.match(headers.get("content-security-policy"), /frame-ancestors 'none'/);
    assert.equal(headers.get("x-content-type-options"), "nosniff");
  }
  const paths = new Set(
    Array.from(
      readFileSync(join(root, "index.html"), "utf8").matchAll(/(?:href|src)="(\/[^"]+)"/g),
      (m) => m[1],
    ),
  );
  assert([...paths].some((p) => p.endsWith(".js")) && [...paths].some((p) => p.endsWith(".css")));
  for (const path of paths) {
    assert(!path.includes("..") && /^\/[\w./-]+$/.test(path));
    const { body, headers } = await get(path);
    assert.equal(sha(body), digest(join(root, path)));
    if (origin !== site && existsSync(join(root, `${path}.gz`))) {
      assert.equal(headers.get("content-encoding"), "gzip");
      assert.match(headers.get("vary"), /accept-encoding/i);
    }
    if (path.endsWith(".js")) assert.match(headers.get("content-type"), /javascript/);
    if (path.endsWith(".css")) assert.match(headers.get("content-type"), /text\/css/);
  }
  const worker = await get("/myplan-sw.js");
  assert.match(worker.headers.get("cache-control"), /no-store/);
  assert.equal(sha(worker.body), digest(join(root, "myplan-sw.js")));
  await get("/plan/api/me", 401);
  await get("/plan/api/admin/session", 401);
}

// Exercise the real Gateway twice on the same listener. Never write the
// production link, mutate the active installation or send an OTP.
export async function rehearse(directory, manifest, old) {
  const stage = mkdtempSync(join(tmpdir(), "myplan-switch-"));
  const link = join(stage, "current");
  const next = { root: realpathSync(join(directory, "web")), hash: manifest.web };
  let gateway;
  try {
    symlinkSync(old.root, link, "dir");
    gateway = spawn(
      process.env.PYTHON || "python3",
      ["-u", "tests/server.py", "--web-link", link, "--port", "0"],
      { stdio: ["ignore", "pipe", "inherit"] },
    );
    const lines = createInterface({ input: gateway.stdout });
    const [line] = await Promise.race([
      once(lines, "line", { signal: AbortSignal.timeout(20000) }),
      once(gateway, "exit").then(() => {
        throw Error("Gateway stopped before rehearsal");
      }),
    ]);
    assert.match(line, /^Loopback [1-9]\d*$/);
    const origin = `http://127.0.0.1:${line.split(" ")[1]}`;
    await probe(old, origin);
    exchange(link, old, next);
    await probe(next, origin);
    exchange(link, next, old);
    await probe(old, origin);
  } finally {
    if (gateway?.pid && gateway.exitCode === null && gateway.signalCode === null) {
      const done = once(gateway, "exit");
      gateway.kill("SIGTERM");
      await done;
    }
    rmSync(stage, { recursive: true, force: true });
  }
}
