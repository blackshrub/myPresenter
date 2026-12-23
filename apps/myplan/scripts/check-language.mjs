import { globSync, readFileSync } from "node:fs";
import { parseSync } from "@babel/core";

const catalog = JSON.parse(readFileSync("src/i18n/id.json", "utf8"));
const variables = (s) =>
  [...s.matchAll(/{{\s*([\w.-]+)\s*}}/g)]
    .map((m) => m[1])
    .sort()
    .join(",");
const keys = new Set();
function collect(node) {
  if (node?.type === "StringLiteral" && node.value.trim()) keys.add(node.value);
  if (node?.type === "ConditionalExpression") {
    collect(node.consequent);
    collect(node.alternate);
  }
}
function scan(node) {
  if (!node || typeof node !== "object") return;
  if (node.type === "CallExpression" && node.callee.name === "t") collect(node.arguments[0]);
  if (node.type === "ObjectProperty" && ["hint", "label"].includes(node.key.name)) collect(node.value);
  if (
    node.type === "VariableDeclarator" &&
    ["status", "stages", "itemLabels", "common"].includes(node.id.name)
  ) {
    for (const prop of node.init?.properties ?? []) collect(prop.value);
  }
  for (const child of Object.values(node)) scan(child);
}
for (const path of globSync("src/**/*.{ts,tsx}")) {
  // A single screen tree is compiled for Web, iOS and Android.
  if (!path.startsWith("src/platform/") && /\.(web|native|ios|android)\.[jt]sx?$/.test(path))
    throw Error(`Keep device adapters in src/platform. Use shared sources for ${path}.`);
  if (path.endsWith(".test.tsx") || path.endsWith(".test.ts") || path.endsWith("contract.ts")) continue;
  const tree = parseSync(readFileSync(path, "utf8"), {
    configFile: false,
    babelrc: false,
    parserOpts: { plugins: ["typescript", "jsx"] },
  });
  if (
    /^src\/(app|features)\//.test(path) &&
    tree.program.body.some(
      (node) =>
        node.type === "ImportDeclaration" &&
        node.source.value === "react-native" &&
        node.specifiers.some((s) => s.imported?.name === "Platform"),
    )
  )
    throw Error(`Keep device capabilities in src/platform and layouts adaptive in ${path}.`);
  scan(tree.program);
}
for (const key of keys) {
  if (["ID", "EN", "中文"].includes(key)) continue;
  if (!catalog[key]?.trim()) throw new Error(`Missing Indonesian translation for ${key}`);
}
for (const [key, translated] of Object.entries(catalog)) {
  if (!translated.trim() || variables(key) !== variables(translated))
    throw new Error(`Check interpolation in ${key}`);
}
console.log(`Validated ${keys.size} UI messages and ${Object.keys(catalog).length} translations.`);
