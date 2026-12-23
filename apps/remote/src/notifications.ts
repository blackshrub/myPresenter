import { useEffect, useRef } from 'react';
import { AppState, Platform } from 'react-native';
import Constants from 'expo-constants';
import { requireOptionalNativeModule } from 'expo';
import type * as Notifications from 'expo-notifications';
import type { Gateway, Language } from './api';

// An older dev client can still present while a new native build is installing.
function physicalDevice(): typeof Notifications | undefined {
  if (!requireOptionalNativeModule('ExpoNotificationScheduler') ||
      !requireOptionalNativeModule<{ isDevice: boolean }>('ExpoDevice')?.isDevice) return;
  return require('expo-notifications');
}

const push = physicalDevice();
push?.setNotificationHandler({
  // The live socket already provides the foreground cue.
  handleNotification: async () => ({
    shouldPlaySound: false, shouldSetBadge: false, shouldShowBanner: false, shouldShowList: false,
  }),
});

export function useReadyNotifications(api: Gateway, language: Language, paired: boolean, prompt: boolean) {
  const registered = useRef<{ token: string | null; language: Language; at: number } | null>(null);
  useEffect(() => {
    if (!paired) registered.current = null;
    const projectId = Constants.easConfig?.projectId ?? Constants.expoConfig?.extra?.eas?.projectId;
    if (!paired || !push || !projectId) return;
    const notifications = push;
    let stopped = false;
    let working = false;
    async function register(rotated = false) {
      if (working || stopped || AppState.currentState !== 'active') return;
      working = true;
      try {
        if (Platform.OS === 'android') {
          await notifications.setNotificationChannelAsync('get-ready', {
            name: language === 'id' ? 'Bersiaplah' : 'Get ready',
            importance: notifications.AndroidImportance.HIGH,
            // The gateway sends a generic cue only, with no invitation or slide data.
            lockscreenVisibility: notifications.AndroidNotificationVisibility.PUBLIC,
            vibrationPattern: [0, 110], sound: 'default',
          });
        }
        let permission = await notifications.getPermissionsAsync();
        if (prompt && !stopped && permission.status === 'undetermined') {
          permission = await notifications.requestPermissionsAsync({
            ios: { allowAlert: true, allowSound: true, allowBadge: false },
          });
        }
        if (stopped || permission.status === 'undetermined') return;
        const prior = registered.current;
        if (!rotated && prior?.language === language && !!prior.token === permission.granted &&
            Date.now() - prior.at < 15 * 60 * 1000) return;
        const token = permission.granted ? (await notifications.getExpoPushTokenAsync({ projectId })).data : null;
        if (stopped) return;
        await api.notifications(token);
        if (!stopped) registered.current = { token, language, at: Date.now() };
      } catch {
        // A failed registration must never block joining or controlling a talk.
        // The next foreground transition refreshes both permission and token.
      } finally { working = false; }
    }
    const sub = AppState.addEventListener('change', state => { if (state === 'active') void register(); });
    const rotate = notifications.addPushTokenListener(() => void register(true));
    void register();
    return () => { stopped = true; sub.remove(); rotate.remove(); };
  }, [api, language, paired, prompt]);
}
