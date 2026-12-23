// Only local routes may be opened. The sharing module holds the actual files.
export function redirectSystemPath({ path }: { path: string; initial: boolean }) {
  try {
    const url = new URL(path, "myplan:///");
    if (url.hostname === "expo-sharing" || url.pathname === "/expo-sharing") return "/rundowns";
    if (["/rundowns", "/templates", "/account", "/admin"].includes(url.pathname))
      return url.pathname + url.search;
  } catch {
    /* A malformed external link must still lead to sign-in. */
  }
  return "/";
}
