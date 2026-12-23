// A browser may only use the HttpOnly cookie set by the gateway.
export async function credentials(_admin = false): Promise<Record<string, string>> {
  return {};
}
export async function storeToken(_token?: string, _admin = false) {}
export const cookiePolicy = "same-origin" as const;
export const apiOrigin = () => globalThis.location.origin;
export const streamFetch: typeof fetch = (...args) => fetch(...args);
