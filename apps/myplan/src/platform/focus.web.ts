// Browsers move focus on pointer down and provide native tab navigation.
export const outsideFieldTaps = {};

// A refresh can remove an action. Preserve a user's new focus while a
// request is pending and never move focus behind another open dialog.
export function focusAction(testID: string, force = false, revealFrom?: string) {
  requestAnimationFrame(() => {
    const dialogs = document.querySelectorAll("dialog[open]");
    const top = dialogs.item(dialogs.length - 1);
    if (!force && document.activeElement !== document.body && document.activeElement !== top) return;
    const el = (top ?? document).querySelector<HTMLElement>(`[data-testid="${testID}"]`);
    if (!el) return;
    // On a long sheet the previous choice can leave the new heading above the viewport.
    if (revealFrom) top?.querySelector(`[data-testid="${revealFrom}"]`)?.scrollIntoView({ block: "start" });
    (el.querySelector<HTMLElement>("textarea,input") ?? el).focus({ preventScroll: true });
    el.scrollIntoView({ block: "nearest" });
  });
}
export function restorePanel() {
  requestAnimationFrame(() => {
    if (document.activeElement !== document.body) return;
    const dialogs = document.querySelectorAll("dialog[open]");
    const root = dialogs.item(dialogs.length - 1) ?? document;
    const target = ["chosen-card", "card-title", "return-focus", "new-document"]
      .map((id) => root.querySelector<HTMLElement>(`[data-testid="${id}"]`))
      .find(Boolean);
    target?.focus({ preventScroll: true });
  });
}
