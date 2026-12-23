export function onConnectivity(change: (active: boolean) => void) {
  const update = () => change(document.visibilityState !== "hidden");
  const events = ["online", "offline", "pageshow", "visibilitychange", "focus"] as const;
  for (const event of events) window.addEventListener(event, update);
  update();
  return () => {
    for (const event of events) window.removeEventListener(event, update);
  };
}
