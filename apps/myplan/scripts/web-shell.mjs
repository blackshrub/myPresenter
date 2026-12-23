import { createHash } from "node:crypto";
import { readdir, readFile, writeFile } from "node:fs/promises";
import { brotliCompressSync, constants, gzipSync } from "node:zlib";
import expo from "expo/config";

// This function is the complete worker. The export step supplies an exact
// allowlist and content hash. Authenticated responses never enter this cache.
function installShell(version, indexIntegrity, manifest) {
  const prefix = "myplan-shell-";
  const name = prefix + version;
  const routes = new Set(["/", "/rundowns", "/templates", "/account"]);
  const resources = new Set(manifest.map(([path]) => path));
  self.addEventListener("push", (event) => {
    if (!event.data) return;
    const { title, body } = event.data.json();
    if (typeof title !== "string" || typeof body !== "string") return;
    event.waitUntil(self.registration.showNotification(title, { body, silent: true }));
  });
  self.addEventListener("notificationclick", (event) => {
    event.notification.close();
    event.waitUntil(
      (async () => {
        const clients = await self.clients.matchAll({ type: "window" });
        if (clients.length) return clients[0].focus();
        return self.clients.openWindow("/rundowns");
      })(),
    );
  });
  self.addEventListener("install", (event) => {
    event.waitUntil(
      (async () => {
        const shell = await caches.open(name);
        try {
          // A release or a rollback can land between two requests. Never
          // install a mixture of pages and code from different exports.
          const options = { credentials: "omit", cache: "reload", redirect: "error" };
          const response = await fetch("/", { ...options, integrity: indexIntegrity });
          if (!response.ok) throw Error("Web shell unavailable");
          await shell.addAll(
            manifest.map(([path, integrity]) => new Request(path, { ...options, integrity })),
          );
          await shell.put("/", response);
        } catch (error) {
          await caches.delete(name);
          throw error;
        }
      })(),
    );
  });
  // Leave the new worker waiting while an editor is open. Never reload it.
  self.addEventListener("activate", (event) => {
    event.waitUntil(
      (async () => {
        for (const key of await caches.keys())
          if (key.startsWith(prefix) && key !== name) await caches.delete(key);
        await self.clients.claim();
      })(),
    );
  });
  self.addEventListener("fetch", (event) => {
    const req = event.request;
    const url = new URL(req.url);
    if (req.method !== "GET" || url.origin !== self.location.origin) return;
    if (req.mode === "navigate" && routes.has(url.pathname) && !url.searchParams.has("akses")) {
      // A network navigation must see a rollback to the previous site.
      event.respondWith(
        fetch(req).catch(async (error) => {
          const response = await caches.match("/", { cacheName: name });
          if (response) return response;
          throw error;
        }),
      );
    } else if (!url.search && resources.has(url.pathname)) {
      event.respondWith(caches.match(req, { cacheName: name }).then((cached) => cached ?? fetch(req)));
    }
  });
}
const dir = new URL("../dist/web/", import.meta.url);
// This stays outside the public tree. Bind the browser gate to the actual
// export configuration, even when verification runs in a different process.
const { exp } = expo.getConfig(process.cwd(), { isPublicConfig: true });
await writeFile(
  new URL("../web-build.json", dir),
  JSON.stringify({
    project: exp.extra?.eas?.projectId ?? null,
    title: exp.web.name,
    local: process.env.MYPLAN_LOCAL_TEST === "1",
  }),
);
// Match the native launch image before React mounts. The hashed image is part
// of the same offline shell as this document.
const mark = await readFile(new URL("../assets/foreground.png", import.meta.url));
const path = `assets/launch-${createHash("sha256").update(mark).digest("hex").slice(0, 20)}.png`;
await writeFile(new URL(path, dir), mark);
const index = new URL("index.html", dir);
const html = await readFile(index, "utf8");
if (!html.includes('<div id="root"></div>') || !html.includes("</head>")) {
  throw Error("Expo HTML entry changed");
}
const firstPaint = `<link rel="preload" as="image" href="/${path}">
<style id="myplan-launch">
#root:empty{background:#191919;align-items:center;justify-content:center}
#root:empty::before{content:"";display:block;width:120px;height:120px;background:url("/${path}") no-repeat center/contain}
@media(prefers-reduced-motion:no-preference){
 #root:empty::before{animation:myplan-mark 420ms cubic-bezier(.2,.7,.2,1) both}
 @keyframes myplan-mark{from{opacity:0;transform:translateY(6px) scale(.88)}to{opacity:1;transform:none}}
}
</style>`;
await writeFile(index, html.replace("</head>", `${firstPaint}</head>`));
const files = (await readdir(dir, { recursive: true }))
  .filter(
    (p) =>
      p === "favicon.ico" || /^(?:_expo|assets)\/.+\.(?:js|css|woff2?|ttf|svg|ico|webp|jpg|png)$/.test(p),
  )
  .sort();
async function integrity(file) {
  const bytes = await readFile(new URL(file, dir));
  // aiohttp negotiates these sidecars for the original URL. Integrity and
  // the offline manifest always describe the same decoded bytes.
  if (bytes.length >= 4096 && /\.(?:js|css)$/.test(file)) {
    await writeFile(new URL(`${file}.gz`, dir), gzipSync(bytes, { level: 9 }));
    await writeFile(
      new URL(`${file}.br`, dir),
      brotliCompressSync(bytes, { params: { [constants.BROTLI_PARAM_QUALITY]: 8 } }),
    );
  }
  return `sha256-${createHash("sha256").update(bytes).digest("base64")}`;
}
const manifest = [];
for (const file of files) manifest.push([`/${file}`, await integrity(file)]);
const inputs = JSON.stringify([await integrity("index.html"), manifest]);
// A failed upgrade of just the worker must not delete the active cache.
const version = createHash("sha256").update(installShell.toString()).update(inputs).digest("hex");
await writeFile(
  new URL("myplan-sw.js", dir),
  `(${installShell.toString()})(${JSON.stringify(version)},...${inputs});\n`,
);
