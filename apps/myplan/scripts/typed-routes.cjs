// Use the same route generator as Expo CLI, including on headless CI.
const { mkdirSync } = require("node:fs");
const { resolve } = require("node:path");
const types = resolve(".expo/types");
mkdirSync(types, { recursive: true });
process.env.EXPO_ROUTER_APP_ROOT = resolve("src/app");
require("@expo/router-server/build/typed-routes").regenerateDeclarations(types);
