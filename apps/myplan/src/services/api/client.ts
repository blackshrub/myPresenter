import ky from "ky";
import { apiOrigin, cookiePolicy, credentials, streamFetch } from "@/platform/credentials";
import { z } from "@/services/validation";
import type { operations } from "./contract";
import { type FileActivity, prefix, routes, type ServiceVisit, type StaleVisit } from "./routes";

type Name = keyof operations;
type Params<K extends Name> = operations[K]["parameters"];
type Field<K extends Name, F extends "path" | "query" | "header"> =
  Params<K> extends Record<F, infer T> ? Record<F, T> : Partial<Record<F, Params<K>[F]>>;
type Body<K extends Name> = operations[K] extends {
  requestBody: { content: { "application/json": infer T } };
}
  ? { body: T }
  : operations[K] extends { requestBody: { content: { "application/octet-stream": unknown } } }
    ? { binary: ArrayBuffer }
    : object;
type Options<K extends Name> = Field<K, "path"> &
  Field<K, "query"> &
  Field<K, "header"> &
  Body<K> & {
    signal?: AbortSignal;
    timeout?: number;
    onHeaders?: (headers: Headers) => void;
    account?: string;
  };
type Payload<T> = T extends { content: { "application/json": infer R } }
  ? R
  : T extends { content: infer C }
    ? [C] extends [never]
      ? undefined
      : ArrayBuffer
    : undefined;
export type Result<K extends Name> = Payload<
  operations[K]["responses"][Extract<keyof operations[K]["responses"], 200 | 201 | 202 | 204 | 206>]
>;

// Both queues restore deadlines from local storage. Invalid or overflowing
// timer delays would cause setTimeout to fire immediately.
export function retryDeadline(until?: number) {
  const now = Date.now();
  return until && Number.isSafeInteger(until) && until > now && until - now <= 0x7fffffff ? until : undefined;
}

export class ApiError extends Error {
  readonly retryAt?: number;
  constructor(
    public status: number,
    message = "",
    public retryAfter = 0,
  ) {
    super(message);
    this.retryAt = retryDeadline(Date.now() + retryAfter * 1000);
  }
}
export const isUnauthorized = (error: unknown) => error instanceof ApiError && error.status === 401;
export function temporary(error: unknown) {
  return !(error instanceof ApiError) || error.status === 429 || error.status === 408 || error.status >= 500;
}

let currentAccount: string | undefined;
export function bindAccount(next?: string) {
  currentAccount = next;
}
export const boundAccount = () => currentAccount;
type Transport = {
  path?: Record<string, string>;
  query?: Record<string, string>;
  header?: Record<string, string | number>;
  account?: string;
  body?: unknown;
  binary?: ArrayBuffer;
  signal?: AbortSignal;
  timeout?: number;
  onHeaders?: (headers: Headers) => void;
};

export function endpoint(key: Name, params?: Record<string, string>) {
  const path = routes[key][1].replace(/\{(\w+)\}/g, (_, k: string) => {
    const value = params?.[k];
    if (!value || value === "." || value === "..") throw Error("Missing route parameter");
    return encodeURIComponent(value);
  });
  return apiOrigin() + prefix + path;
}

async function headers(key: Name, options: Transport) {
  const admin = routes[key][1].startsWith("/admin/");
  const scope = options.account ?? currentAccount;
  const result = await credentials(admin);
  if (!admin && scope && key !== "authenticate") result["X-MyPlan-Account"] = scope;
  for (const [name, value] of Object.entries(options.header ?? {})) result[name] = String(value);
  if (options.binary) result["Content-Type"] = "application/octet-stream";
  return result;
}

// A retry of a mutation must preserve the operation ID and verify the account.
// Keep retry ownership in the transfer and draft queues, never in the transport.
export async function call<K extends Exclude<Name, "watch">>(
  key: K,
  ...args: Record<never, never> extends Options<K> ? [options?: Options<K>] : [options: Options<K>]
): Promise<Result<K>> {
  const options = (args[0] ?? {}) as Transport;
  const response = await ky(endpoint(key, options.path), {
    method: routes[key][0],
    retry: 0,
    credentials: cookiePolicy,
    redirect: "error",
    ...(options.query ? { searchParams: options.query } : {}),
    timeout: options.timeout ?? 20000,
    signal: options.signal,
    headers: await headers(key, options),
    throwHttpErrors: false,
    ...(options.binary ? { body: options.binary } : options.body !== undefined ? { json: options.body } : {}),
  });
  if (!response.ok) {
    const text = await response.text();
    let message = text;
    if (response.headers.get("content-type")?.includes("application/json")) {
      try {
        message = JSON.parse(text).message ?? "";
      } catch {
        message = "";
      }
    }
    throw new ApiError(
      response.status,
      message.length < 300 && !message.includes("<") ? message : "",
      Number(response.headers.get("Retry-After") ?? 0),
    );
  }
  options.onHeaders?.(response.headers);
  if (response.status === 204) return undefined as Result<K>;
  if (response.headers.get("content-type")?.includes("application/json"))
    return response.json() as Promise<Result<K>>;
  return response.arrayBuffer() as Promise<Result<K>>;
}

export type ServiceClock = ServiceVisit | StaleVisit | null;
const elapsed = z.int().nonnegative();
const visit = z.union([
  z.object({ document: z.string(), stale: z.literal(true), second: elapsed.nullable() }),
  z.object({
    document: z.string(),
    revision: z.string(),
    segment: z.string(),
    item: z.string(),
    run: elapsed,
    second: elapsed,
    elapsed,
    skipped: z.array(z.string()),
    estimate: z.int().nullable(),
    stage: z.int().nullable().optional(),
    running: z.boolean().nullable().optional(),
  }),
]);

// A malformed, cleared or out-of-date position must never look like a current cue.
function position(frame: string): ServiceClock {
  const line = frame.match(/^data: *(.+)$/m)?.[1];
  if (!line) return null;
  try {
    return visit.safeParse(JSON.parse(line)).data ?? null;
  } catch {
    return null;
  }
}

const transfers = z.object({
  download: z.object({ id: z.string(), version: z.string(), transferred: elapsed }).optional(),
  upload: z.object({ name: z.string(), bytes: z.int().positive(), transferred: elapsed }).optional(),
});

function activity(frame: string): FileActivity {
  try {
    return transfers.safeParse(JSON.parse(frame.match(/^data: *(.+)$/m)?.[1] ?? "")).data ?? {};
  } catch {
    return {};
  }
}

export async function subscribe(
  booth: string,
  account: string,
  signal: AbortSignal,
  notify: (name: "ready" | "booth" | "expired" | "disconnected") => void,
  service: (value: ServiceClock) => void,
  progress: (value: FileActivity) => void,
) {
  const response = await streamFetch(endpoint("watch", { id: booth }), {
    signal,
    credentials: cookiePolicy,
    redirect: "error",
    headers: { ...(await headers("watch", { account })), Accept: "text/event-stream" },
  });
  if (!response.ok || !response.body) throw new ApiError(response.status);
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let partial = "";
  try {
    while (!signal.aborted) {
      const chunk = await reader.read();
      if (chunk.done) break;
      partial += decoder.decode(chunk.value, { stream: true });
      const frames = partial.replace(/\r\n/g, "\n").split("\n\n");
      partial = frames.pop() ?? "";
      for (const frame of frames) {
        const name = frame.match(/^event:\s*(\w+)/m)?.[1];
        if (name === "expired" || name === "booth" || name === "disconnected") notify(name);
        else if (name === "service") service(position(frame));
        else if (name === "transfers") progress(activity(frame));
        else if (frame.startsWith(": Ready")) notify("ready");
      }
    }
  } finally {
    await reader.cancel().catch(() => {});
  }
}
