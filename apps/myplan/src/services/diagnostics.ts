import type { ErrorEvent } from "@sentry/react-native";
import Constants from "expo-constants";
import { Platform } from "react-native";

const supported = new Set([
  "Error",
  "TypeError",
  "RangeError",
  "ReferenceError",
  "SyntaxError",
  "URIError",
  "UpdateError",
]);
// GlitchTip's client key for myplan. It is public by design and ships in the app.
const dsn = "https://cbb363da7782425fa6df938660a6e8be@errors.gkbj.org/11";
let client: typeof import("@sentry/react-native") | undefined;

// Construct the wire event from a small allowlist. Even an exception message,
// local path, component prop or query string may include private material.
export function sanitized(event: ErrorEvent): ErrorEvent | null {
  const error = event.exception?.values?.at(-1);
  if (!error) return null;
  const type = error.type && supported.has(error.type) ? error.type : "Error";
  const frames = error.stacktrace?.frames
    ?.flatMap(({ lineno, colno }) =>
      Number.isSafeInteger(lineno)
        ? [
            {
              filename: "app.bundle",
              lineno,
              colno: Number.isSafeInteger(colno) ? colno : undefined,
              in_app: true,
            },
          ]
        : [],
    )
    .slice(-30);
  return {
    type: undefined,
    event_id: event.event_id && /^[a-f\d]{32}$/i.test(event.event_id) ? event.event_id : undefined,
    timestamp: Number.isFinite(event.timestamp) ? event.timestamp : undefined,
    release: Constants.expoConfig?.version,
    platform: "javascript",
    tags: { target: Platform.OS },
    level: "error",
    exception: { values: [{ type, value: "myPlan", ...(frames?.length && { stacktrace: { frames } }) }] },
  };
}

export async function startDiagnostics() {
  if (
    !dsn ||
    __DEV__ ||
    Constants.expoConfig?.scheme === "myplan-test" ||
    client ||
    (Platform.OS === "web" &&
      (typeof location === "undefined" || location.origin !== "https://plan.gkbj.org"))
  )
    return;
  // Keep the SDK out of the critical path on Web and out of sessions
  // without a configured destination. It must never delay authentication.
  const sdk = await import("@sentry/react-native");
  sdk.init({
    dsn,
    sendDefaultPii: false,
    enableNative: false,
    enableAutoSessionTracking: false,
    enableAutoPerformanceTracing: false,
    enableLogs: false,
    attachScreenshot: false,
    attachViewHierarchy: false,
    maxBreadcrumbs: 0,
    beforeBreadcrumb: () => null,
    beforeSend: sanitized,
    beforeSendTransaction: () => null,
  });
  client = sdk;
}
export function reportUpdateFailure() {
  const problem = new Error();
  problem.name = "UpdateError";
  client?.captureException(problem);
}
