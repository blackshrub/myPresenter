import { requireOptionalNativeModule } from "expo";
import type { NotificationTaskPayload } from "expo-notifications";
import { isUpdateReady } from "./push-data";

// The silent "update ready" push of myGKBJ and myPastoral. The phone downloads
// the update in the background and starts it at the next safe opening. iOS
// limits these pushes, so the check at launch stays the guarantee.
const TASK = "ota-ready-push";
// Development clients built before 1.0.2 have no task manager.
if (requireOptionalNativeModule("ExpoTaskManager") && requireOptionalNativeModule("ExpoPushTokenManager")) {
  const tasks: typeof import("expo-task-manager") = require("expo-task-manager");
  const notifications: typeof import("expo-notifications") = require("expo-notifications");
  const updates: typeof import("expo-updates") = require("expo-updates");
  const result = notifications.BackgroundNotificationTaskResult;
  tasks.defineTask<NotificationTaskPayload>(TASK, async ({ data, error }) => {
    if (error || !data || "actionIdentifier" in data || !isUpdateReady(data.data?.dataString))
      return result.NoData;
    if (__DEV__ || !updates.isEnabled) return result.NoData;
    try {
      if (!(await updates.checkForUpdateAsync()).isAvailable) return result.NoData;
      return (await updates.fetchUpdateAsync()).isNew ? result.NewData : result.NoData;
    } catch {
      return result.Failed;
    }
  });
  notifications.registerTaskAsync(TASK).catch(() => {});
}
