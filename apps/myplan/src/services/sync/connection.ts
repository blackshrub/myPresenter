import { skipToken, useQuery } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { queries, revalidate, useSession, verify } from "@/features/auth/session";
import { onConnectivity } from "@/platform/connectivity";
import { put, read } from "@/platform/offline";
import {
  boundAccount,
  call,
  isUnauthorized,
  type ServiceClock,
  subscribe,
  temporary,
} from "@/services/api/client";
import type { Booth, FileActivity, Snapshot } from "@/services/api/routes";
import { useUI } from "@/stores/ui";
import { scope } from "./keys";

export function usePresence() {
  const presence = useUI((s) => s.presence);
  useEffect(
    () =>
      // A network event is a reason to probe. The gateway may be reachable on
      // a private LAN even if the system thinks it has no Internet connection.
      onConnectivity((active) => {
        presence(active);
        if (active) void revalidate();
      }),
    [presence],
  );
}

export const snapshotKey = (account: string, id: string) => ["snapshot", account, id] as const;
export function refresh(account: string, id: string) {
  return queries.invalidateQueries({ queryKey: snapshotKey(account, id) });
}

const clockKey = (account: string, id: string) => ["service", account, id] as const;

// Never persist an on-air position. Only the clock and the active cue subscribe
// to these frames. They cannot advance revisions or invalidate a draft.
export function useService<T>(id: string, select: (value: ServiceClock) => T) {
  const {
    me: { account },
  } = useSession();
  return useQuery<ServiceClock, Error, T>({
    queryKey: clockKey(account, id),
    queryFn: skipToken,
    select,
  }).data;
}

// Isolate transfer frames by account and booth. A byte tick must never
// invalidate the editor query, rewrite a draft or be restored from disk.
const activityKey = (account: string, id: string) => ["file-activity", account, id] as const;

export function useFileActivity<T>(id: string, select: (value: FileActivity) => T) {
  const {
    me: { account },
  } = useSession();
  return useQuery<FileActivity, Error, T>({ queryKey: activityKey(account, id), queryFn: skipToken, select })
    .data;
}

export function useSnapshot(booth: Booth) {
  const {
    me: { account },
    verified,
  } = useSession();
  const active = useUI((s) => s.active);
  const generation = useUI((s) => s.generation);
  const id = booth.id;
  const key = `${scope(account, id)}snapshot`;
  const [broadcast, setBroadcast] = useState<"opening" | "open" | "retry">("opening");
  const [hasConnection, setConnection] = useState(false);
  const [storage, setStorage] = useState(true);
  const query = useQuery({
    queryKey: snapshotKey(account, id),
    queryFn: async ({ signal }) => {
      try {
        if (!verified) throw new TypeError("offline");
        const value = await call("snapshot", { path: { id }, account, signal });
        if (boundAccount() !== account || signal.aborted) throw new TypeError("inactive");
        setConnection(true);
        await put("cache", key, value).then(
          () => setStorage(true),
          () => setStorage(false),
        );
        return value;
      } catch (e) {
        if (signal.aborted) throw e;
        setConnection(false);
        if (isUnauthorized(e)) void revalidate();
        if (!temporary(e)) throw e;
        const prior =
          queries.getQueryData<Snapshot>(snapshotKey(account, id)) ?? (await read<Snapshot>("cache", key));
        if (prior) return { ...prior, confirmed: false };
        throw e;
      }
    },
    refetchInterval: active && (broadcast === "retry" || !hasConnection) ? 12000 : false,
  });
  useEffect(() => {
    if (!active || !verified) {
      setConnection(false);
      return;
    }
    let timer: ReturnType<typeof setTimeout> | undefined;
    let fetchTimer: ReturnType<typeof setTimeout> | undefined;
    const stream = new AbortController();
    let wait = 1000;
    const serviceKey = clockKey(account, id);
    let stale: ReturnType<typeof setTimeout> | undefined;
    const fileKey = activityKey(account, id);
    function loseClock() {
      queries.setQueryData<FileActivity>(fileKey, {});
      clearTimeout(stale);
      queries.setQueryData<ServiceClock>(serviceKey, (value) =>
        value ? { document: value.document, second: value.second, stale: true } : value,
      );
    }
    const changed = () => {
      if (fetchTimer) return;
      fetchTimer = setTimeout(() => {
        fetchTimer = undefined;
        if (!stream.signal.aborted) {
          void refresh(account, id);
          void queries.invalidateQueries({ queryKey: ["booths", account] });
        }
      }, 180);
    };
    async function open() {
      try {
        setBroadcast("opening");
        await verify(account, stream.signal);
        if (stream.signal.aborted || generation !== useUI.getState().generation) return;
        // Always read after opening the stream. SSE has no event history.
        await subscribe(
          id,
          account,
          stream.signal,
          (event) => {
            if (stream.signal.aborted || generation !== useUI.getState().generation) return;
            if (event === "expired" || event === "disconnected") {
              if (event === "expired") void revalidate();
              else void queries.invalidateQueries({ queryKey: ["booths", account] });
              loseClock();
              stream.abort();
              return;
            }
            setBroadcast("open");
            wait = 1000;
            changed();
          },
          (value) => {
            if (stream.signal.aborted || generation !== useUI.getState().generation) return;
            clearTimeout(stale);
            queries.setQueryData<ServiceClock>(serviceKey, value);
            if (value && !("stale" in value)) stale = setTimeout(loseClock, 8000);
          },
          (activity) => {
            if (!stream.signal.aborted && generation === useUI.getState().generation)
              queries.setQueryData<FileActivity>(fileKey, activity);
          },
        );
      } catch (e) {
        if (isUnauthorized(e)) {
          void revalidate();
          return;
        }
      }
      if (!stream.signal.aborted) {
        loseClock();
        setBroadcast("retry");
        changed();
        timer = setTimeout(open, wait);
        wait = Math.min(30000, wait * 2);
      }
    }
    void open();
    return () => {
      stream.abort();
      loseClock();
      clearTimeout(timer);
      clearTimeout(fetchTimer);
    };
  }, [id, account, active, verified, generation]);
  return { query, reachable: verified && hasConnection && !query.isError, storage, broadcast };
}
