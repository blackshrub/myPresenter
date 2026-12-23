// The OS runtimes are exercised in Maestro. Component tests use the
// libraries' own synchronous doubles for the native animation bindings.
jest.mock("react-native-keyboard-controller", () => require("react-native-keyboard-controller/jest"));
jest.mock("@/platform/preferences", () => ({ getPref: () => "en", setPref: jest.fn() }));
jest.mock("react-native-worklets", () => require("react-native-worklets/src/mock"));
// 4.7 imports its index even in the mock. There is no Fabric CSS runtime in Jest.
jest.mock("react-native-reanimated/src/initializers.native", () => ({
  initializeReanimatedModule: () => {},
}));
jest.mock("react-native-reanimated", () => require("react-native-reanimated/mock"));
