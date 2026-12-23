const project = (platform) => ({
  displayName: platform,
  preset: `jest-expo/${platform}`,
  setupFilesAfterEnv: ["<rootDir>/tests/setup.cjs"],
  testMatch: ["<rootDir>/src/**/*.test.ts?(x)", "<rootDir>/tests/**/*.test.ts?(x)"],
  moduleNameMapper: { "^@/(.*)$": "<rootDir>/src/$1" },
  transformIgnorePatterns: [
    "/node_modules/(?!(react-native|@react-native|expo|@expo|@sentry/react-native|phosphor-react-native|@gluestack-ui|ky|@noble))",
    "/node_modules/react-native-reanimated/plugin/",
    "/node_modules/@react-native/babel-preset/",
  ],
});
module.exports = { testTimeout: 60000, projects: [project("ios"), project("android")] };
