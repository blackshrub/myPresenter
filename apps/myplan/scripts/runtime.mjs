import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { resolve } from "node:path";

export const phones = ["ios", "android"];

// Resolve both native runtimes with the Expo SDK locked to this app. Never
// copy runtime IDs from the client, a different project or a previous export.
export function runtimes(cwd = process.cwd()) {
  const cli = resolve(cwd, "node_modules/expo-updates/bin/cli.js");
  return Object.fromEntries(
    phones.map((platform) => {
      const result = execFileSync(
        process.execPath,
        [cli, "runtimeversion:resolve", "--platform", platform, "--workflow", "managed"],
        {
          cwd,
          encoding: "utf8",
          maxBuffer: 8 * 1024 * 1024,
          env: { ...process.env, NODE_ENV: "production", EXPO_NO_TELEMETRY: "1" },
        },
      );
      const { runtimeVersion } = JSON.parse(result);
      assert.match(runtimeVersion, /^[a-f0-9]{40}$/);
      return [platform, runtimeVersion];
    }),
  );
}
if (import.meta.main) console.log(JSON.stringify(runtimes()));
