import { createContext, type ReactNode, useContext, useEffect, useState, useSyncExternalStore } from "react";
import { Waiting } from "@/components/controls";
import { useSession } from "@/features/auth/session";
import { useT } from "@/i18n";
import { useUI } from "@/stores/ui";
import { DraftQueue } from "./drafts";

const Work = createContext<DraftQueue | null>(null);
export function Drafts({
  children,
  booth,
  scope,
  reachable,
}: {
  children: ReactNode;
  booth: string;
  scope: string;
  reachable: boolean;
}) {
  const {
    me: { account },
  } = useSession();
  const active = useUI((s) => s.active);
  const generation = useUI((s) => s.generation);
  const t = useT();
  const [loaded, ready] = useState(false);
  const [queue] = useState(() => new DraftQueue(account, booth, scope));
  useEffect(() => {
    let mounted = true;
    void queue.start().then(() => {
      if (mounted) ready(true);
    });
    return () => {
      mounted = false;
      queue.stop();
    };
  }, [queue]);
  useEffect(() => {
    queue.connect(active && reachable, generation);
  }, [active, reachable, generation, queue]);
  if (!loaded) return <Waiting label={t("Opening drafts…")} />;
  return <Work.Provider value={queue}>{children}</Work.Provider>;
}
// A job is mutated in place. Subscribe to the actual saved record so memoized
// callers also see a rejected creation when the route and job ID are stable.
export function useDraftRecord(queue: DraftQueue, id?: string) {
  return useSyncExternalStore(queue.subscribe, () => (id ? queue.jobs.get(id)?.record : undefined));
}
export function useDrafts() {
  const queue = useContext(Work);
  if (!queue) throw Error("Missing draft queue");
  useSyncExternalStore(queue.subscribe, queue.state, queue.state);
  return queue;
}
