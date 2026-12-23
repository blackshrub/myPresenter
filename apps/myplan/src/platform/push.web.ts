export const canNotify =
  typeof window !== "undefined" &&
  window.isSecureContext &&
  "serviceWorker" in navigator &&
  "PushManager" in window &&
  "Notification" in window;

export async function subscribePush(publicKey: string, _name: string, prompt: boolean) {
  if (!canNotify) return;
  let permission = Notification.permission;
  if (prompt && permission === "default") permission = await Notification.requestPermission();
  if (permission !== "granted") return;
  const registration = await navigator.serviceWorker.getRegistration("/");
  if (!registration?.active) throw Error("Worker unavailable");
  const push = registration.pushManager;
  const current = await push.getSubscription();
  const subscription =
    current ??
    (prompt ? await push.subscribe({ userVisibleOnly: true, applicationServerKey: publicKey }) : undefined);
  if (!subscription) return;
  const { keys } = subscription.toJSON();
  if (!keys?.auth || !keys.p256dh) throw Error("Missing subscription keys");
  return { endpoint: subscription.endpoint, auth: keys.auth, p256dh: keys.p256dh };
}
