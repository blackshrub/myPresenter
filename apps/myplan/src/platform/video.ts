import type { VideoSource } from "expo-video";
import { apiOrigin, credentials } from "./credentials";

// Native image and player range requests use the same credentials as Ky.
// Web uses the existing same-origin cookie. No credentials go into a URI.
export async function privateMedia(
  url: string,
  account: string,
): Promise<{ uri: string; headers?: Record<string, string> }> {
  const source = new URL(url);
  if (
    source.origin !== apiOrigin() ||
    !source.pathname.startsWith("/plan/api/booths/") ||
    source.username ||
    source.password ||
    source.hash ||
    !account
  )
    throw Error("Invalid preview source");
  const auth = await credentials();
  if (!auth["X-MyPlan-Client"]) return { uri: source.href };
  if (!auth.Authorization) throw Error("Sign in again");
  return { uri: source.href, headers: { ...auth, "X-MyPlan-Account": account } };
}

export async function privateVideo(url: string, account: string): Promise<VideoSource> {
  const source = await privateMedia(url, account);
  return source.headers ? { ...source, useCaching: false } : source;
}
