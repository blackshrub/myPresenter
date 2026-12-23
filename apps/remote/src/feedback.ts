import { AccessibilityInfo, AppState, Platform, Vibration } from 'react-native';
import * as Haptics from 'expo-haptics';
import * as Network from 'expo-network';

// Shared by Home and Standby. Keep the latch through a socket switch or stale
// reading. Another card in the same two-card window must not buzz again.
const notified = new Set<string>();
export function readyCue(code: string, ready: boolean | undefined) {
  if (ready === false) notified.delete(code);
  if (!ready || notified.has(code) || AppState.currentState !== 'active') return;
  notified.add(code);
  AccessibilityInfo.isReduceMotionEnabled().then(reduced => {
    if (reduced || !notified.has(code) || AppState.currentState !== 'active') return;
    if (Platform.OS === 'android') Vibration.vibrate(110);
    else return Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  }).catch(() => {});
}

export function slideTick() {
  if (AppState.currentState === 'active') Haptics.selectionAsync().catch(() => {});
}

// An interface change can leave an apparently open socket on the old route.
// Ignore network quality changes, which can be frequent on a crowded network.
export function watchRoute(changed: (online: boolean) => void) {
  let previous: string | undefined;
  let active = true;
  function update(state: Network.NetworkState) {
    if (!active || !state.type || state.type === Network.NetworkStateType.UNKNOWN) return;
    const online = state.isConnected !== false && state.type !== Network.NetworkStateType.NONE;
    const route = online ? state.type : 'offline';
    const notify = previous !== route && (previous != null || !online);
    previous = route;
    if (notify) changed(online);
  }
  const sub = Network.addNetworkStateListener(update);
  Network.getNetworkStateAsync().then(state => { if (!previous) update(state); }).catch(() => {});
  return () => { active = false; sub.remove(); };
}
