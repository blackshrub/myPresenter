import { requireOptionalNativeModule } from "expo";
import Constants from "expo-constants";
import { Platform } from "react-native";
import { isUpdateReady } from "./push-data";

// Older development clients must still be able to open the editor.
const notifications: typeof import("expo-notifications") | undefined = requireOptionalNativeModule(
  "ExpoNotificationPermissionsModule",
)
  ? require("expo-notifications")
  : undefined;
const projectId = Constants.easConfig?.projectId ?? Constants.expoConfig?.extra?.eas?.projectId;
export const canNotify = !!notifications && !!projectId;
notifications?.setNotificationHandler({
  handleNotification: async ({ request }) => {
    const visible = !isUpdateReady(request.content.data);
    return {
      shouldShowBanner: visible,
      shouldShowList: visible,
      shouldPlaySound: false,
      shouldSetBadge: false,
    };
  },
});

export async function subscribePush(_publicKey: string, name: string, prompt: boolean) {
  if (!notifications || !projectId) return;
  if (Platform.OS === "android" && prompt) {
    await notifications.setNotificationChannelAsync("booth-receipts", {
      name,
      importance: notifications.AndroidImportance.DEFAULT,
      sound: null,
    });
  }
  let permission = await notifications.getPermissionsAsync();
  if (prompt && !permission.granted && permission.canAskAgain) {
    permission = await notifications.requestPermissionsAsync({
      ios: { allowAlert: true, allowBadge: false, allowSound: false },
    });
  }
  if (!permission.granted) return;
  const token = await notifications.getExpoPushTokenAsync({ projectId });
  return { endpoint: token.data };
}
