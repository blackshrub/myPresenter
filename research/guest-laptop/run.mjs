// Runs the bench on one machine: the receiver, then headless Chrome as the sender, once per setting.
// node research/guest-laptop/run.mjs [seconds]   (Playwright comes from apps/myplan)
import { spawn } from "node:child_process";
import { writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const { chromium } = createRequire(join(here, "../../apps/myplan/package.json"))("@playwright/test");
const seconds = Number(process.argv[2] || 20);
const ip = process.env.BENCH_IP || "127.0.0.1";
const bin = process.env.BENCH_BIN || join(here, "../../target/release/guest-bench");
const settings = [
  { codec: "h264", fps: 60, kbps: 12000, scene: "slides", hint: "motion" },
  { codec: "h264", fps: 60, kbps: 12000, scene: "video", hint: "motion" },
  { codec: "vp8", fps: 60, kbps: 12000, scene: "slides", hint: "motion" },
  { codec: "h264", fps: 30, kbps: 8000, scene: "slides", hint: "motion" },
  { codec: "h264", fps: 60, kbps: 12000, scene: "slides", hint: "motion", start: 0 },
];
const results = [];
for (const s of settings) {
  const port = 8100 + results.length;
  const receiver = spawn(bin, ["--ip", ip, "--port", String(port), "--seconds", String(seconds)]);
  const lines = [];
  let out = "";
  receiver.stdout.on("data", (d) => {
    out += d;
    const parts = out.split("\n");
    out = parts.pop();
    lines.push(...parts.filter(Boolean).map((l) => JSON.parse(l)));
  });
  receiver.stderr.on("data", (d) => process.stderr.write(`  ${d}`));
  const done = new Promise((ok) => receiver.on("exit", ok));
  await new Promise((ok) => setTimeout(ok, 300));
  const browser = await chromium.launch({
    executablePath: process.env.CHROME || "/opt/google/chrome/chrome",
    args: ["--disable-background-timer-throttling", "--disable-renderer-backgrounding"],
  });
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
  const query = new URLSearchParams({ auto: "1", ...Object.fromEntries(Object.entries(s).map(([k, v]) => [k, String(v)])) });
  await page.goto(`http://${ip}:${port}/?${query}`);
  const timer = setTimeout(() => receiver.kill(), (seconds + 25) * 1000);
  await done;
  clearTimeout(timer);
  await browser.close();
  const summary = lines.find((l) => l.summary)?.summary;
  const sender = lines.filter((l) => l.sender).map((l) => l.sender).slice(3);
  const mean = (k) => sender.length ? Math.round((sender.reduce((a, x) => a + (x[k] || 0), 0) / sender.length) * 10) / 10 : null;
  const row = {
    ...s, summary,
    sender: { fps_sent: mean("sent"), encode_ms: mean("encode_ms"), kbps: mean("kbps"), encoder: sender.at(-1)?.encoder,
      limit: [...new Set(sender.map((x) => x.limit))].join(","), size: sender.at(-1) && `${sender.at(-1).w}x${sender.at(-1).h}` },
    seconds_log: lines.filter((l) => l.t !== undefined),
  };
  results.push(row);
  const lat = summary?.latency;
  console.log(`${s.codec} ${s.fps}fps ${s.scene} start=${s.start ?? 1}: shown ${summary?.fps ?? "-"} fps, latency median ${lat?.median} p95 ${lat?.p95} max ${lat?.max} ms, decode median ${summary?.decode?.median} ms, sent ${row.sender.fps_sent} fps at ${row.sender.kbps} kbps, encode ${row.sender.encode_ms} ms (${row.sender.encoder}, ${row.sender.limit}), skipped ${summary?.skipped}`);
}
const file = join(here, "results", `${process.env.BENCH_NAME || "loopback"}.json`);
writeFileSync(file, JSON.stringify(results, null, 1));
console.log(`wrote ${file}`);
