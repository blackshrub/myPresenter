// An update reaches only builds with the same runtime. Keep files that never
// enter the native app out of it, or the next OTA finds no phone.
const { DEFAULT_SOURCE_SKIPS, SourceSkips } = require("expo/fingerprint");

/** @type {import('expo/fingerprint').Config} */
module.exports = {
  sourceSkips: DEFAULT_SOURCE_SKIPS | SourceSkips.GitIgnore | SourceSkips.PackageJsonScriptsAll,
};
