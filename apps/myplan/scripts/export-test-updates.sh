#!/usr/bin/env bash
# Rebuild JS in an isolated copy of this commit with the original 8-point
# radius. Both bundles target the same installed test runtimes.
set -euo pipefail
cd "$(dirname "$0")/.."
base=$(mktemp -d)
trap 'rm -rf -- "$base"' EXIT
git -C ../.. archive HEAD:apps/myplan | tar -x -C "$base"
(
  cd "$base"
  node - <<'JS'
const fs=require("node:fs");
const file="src/theme/tokens.ts";
const source=fs.readFileSync(file,"utf8");
const expected=require("./tests/service.json").buttonRadius;
if (!source.includes("control: "+expected+",")) throw Error("Check the shared control radius");
fs.writeFileSync(file,source.replace("control: "+expected+",","control: 8,"));
JS
  pnpm install --frozen-lockfile --prefer-offline --prod=false
  unset MYPLAN_LOCAL_TEST MYPLAN_TEST_UPDATES
  pnpm build:web
)
mkdir -p dist
rm -rf dist/baseline
cp -R "$base/dist/web" dist/baseline
export NODE_ENV=production MYPLAN_LOCAL_TEST=1 MYPLAN_TEST_UPDATES=1 SENTRY_DISABLE_AUTO_UPLOAD=true
(cd "$base" && pnpm build:ota)
pnpm build:ota
pnpm exec expo config --type public --json > dist/ota/config.json
node scripts/runtime.mjs > dist/ota/runtime.json
node - "$base/dist/ota" dist/ota <<'JS'
const fs = require("node:fs");
const assert = require("node:assert/strict");
const [old, now] = process.argv.slice(2);
const meta = dir => JSON.parse(fs.readFileSync(dir+"/metadata.json")).fileMetadata;
for (const platform of ["ios","android"]){
  const previous=meta(old)[platform];
  const current=meta(now)[platform];
  assert.deepEqual(previous.assets.map(a=>a.path).sort(),current.assets.map(a=>a.path).sort());
  assert.notEqual(previous.bundle,current.bundle);
  fs.copyFileSync(old+"/"+previous.bundle,now+"/baseline-"+platform+".hbc");
}
JS
