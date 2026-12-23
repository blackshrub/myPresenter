import fs from "node:fs";
import path from "node:path";
import type { ExpoConfig } from "expo/config";
import { version } from "./package.json";

const projectId = "5c277948-22fd-4f13-931a-d9a1724a8e63";
const testing = process.env.MYPLAN_LOCAL_TEST === "1";
const testUpdates = testing && process.env.MYPLAN_TEST_UPDATES === "1";
// The Mac development bridge can remain connected during release checks.
const testOrigin = testUpdates
  ? `http://127.0.0.1:${require("./tests/service.json").updatesPort}`
  : "http://127.0.0.1:18745";
const updateUrl = testUpdates
  ? `${testOrigin}/__updates`
  : !testing
    ? `https://u.expo.dev/${projectId}`
    : undefined;
const identifier = testing ? "org.gkbj.myplan.test" : "org.gkbj.myplan";
const formats = [
  "application/pdf",
  "application/vnd.openxmlformats-officedocument.presentationml.presentation",
  "image/png",
  "image/jpeg",
  "image/webp",
  "video/mp4",
];

// The Expo account that builds and updates the app: its name is in the file `expo-owner`, which is not in the repository.
const ownerFile = path.join(__dirname, "expo-owner");
const owner = fs.existsSync(ownerFile) ? fs.readFileSync(ownerFile, "utf8").trim() : undefined;

const config: ExpoConfig = {
  name: "myPlan",
  owner,
  slug: "myplan",
  scheme: testing ? "myplan-test" : "myplan",
  version,
  orientation: "default",
  userInterfaceStyle: "light",
  icon: "./assets/icon.png",
  ios: {
    bundleIdentifier: identifier,
    supportsTablet: true,
    // The silent "update ready" push wakes the app to download an OTA.
    infoPlist: { ITSAppUsesNonExemptEncryption: false, UIBackgroundModes: ["remote-notification"] },
  },
  android: {
    package: identifier,
    // Committed, so anyone can compute the runtime of a store build again.
    ...(testing ? {} : { googleServicesFile: "./google-services.json" }),
    // The system picker grants access to selected files. No overlay, library
    // access or biometric prompt is part of the PIC workflow.
    allowBackup: false,
    blockedPermissions: [
      "android.permission.SYSTEM_ALERT_WINDOW",
      "android.permission.READ_EXTERNAL_STORAGE",
      "android.permission.WRITE_EXTERNAL_STORAGE",
      "android.permission.USE_BIOMETRIC",
      "android.permission.USE_FINGERPRINT",
    ],
    adaptiveIcon: { foregroundImage: "./assets/foreground.png", backgroundColor: "#191919" },
    softwareKeyboardLayoutMode: "resize",
  },
  web: {
    name: "myPlan: Worship & Service",
    shortName: "myPlan",
    bundler: "metro",
    output: "single",
    favicon: "./assets/icon.png",
  },
  experiments: { typedRoutes: true, reactCompiler: true },
  plugins: [
    // The tab routes are tiny. Loading them together avoids an empty scene
    // while the first visit to Templates or Account suspends.
    ["expo-router", { asyncRoutes: { web: false } }],
    // Use the selected app's scheme. A shared exp+myplan would also open production.
    ["expo-dev-client", { addGeneratedScheme: false }],
    "expo-font",
    "expo-notifications",
    ["expo-splash-screen", { backgroundColor: "#191919", image: "./assets/foreground.png", imageWidth: 120 }],
    ["expo-secure-store", { faceIDPermission: false }],
    ["expo-build-properties", { android: { usesCleartextTraffic: testing } }],
    [
      "expo-sharing",
      {
        android: { enabled: true, singleShareMimeTypes: formats, multipleShareMimeTypes: formats },
        ios: {
          enabled: true,
          appGroupId: `group.${identifier}.share`,
          activationRule: {
            supportsFileWithMaxCount: 24,
            supportsImageWithMaxCount: 24,
            supportsMovieWithMaxCount: 1,
          },
        },
      },
    ],
  ],
  runtimeVersion: { policy: "fingerprint" },
  updates: updateUrl
    ? {
        url: updateUrl,
        checkAutomatically: "ON_ERROR_RECOVERY",
        fallbackToCacheTimeout: 0,
        ...(testUpdates && { requestHeaders: { "expo-channel-name": "myplan-local" } }),
      }
    : { enabled: false },
  extra: {
    ...(!testing ? { eas: { projectId } } : {}),
    origin: testing ? testOrigin : "https://plan.gkbj.org",
  },
};
export default config;
