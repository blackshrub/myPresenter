import { QueryClient, useQuery } from "@tanstack/react-query";
import { createContext, type ReactNode, useContext, useEffect, useState } from "react";
import { View } from "react-native";
import { Button, Notice, styles, Waiting } from "@/components/controls";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { onConnectivity } from "@/platform/connectivity";
import { storeToken } from "@/platform/credentials";
import { put, read, removeAll } from "@/platform/offline";
import { getPref, setPref, watchPref } from "@/platform/preferences";
import { ApiError, bindAccount, boundAccount, call, isUnauthorized, temporary } from "@/services/api/client";
import type { Identity, SignIn } from "@/services/api/routes";
import { Guidelines } from "./guidelines";
import { Login } from "./login";

export const queries = new QueryClient({
  defaultOptions: {
    queries: { staleTime: 5000, retry: false, networkMode: "always", refetchOnWindowFocus: false },
    mutations: { retry: false, networkMode: "always" },
  },
});
type SignedIn = { me: Identity; verified: boolean };
type State = SignedIn & { signOut: () => Promise<void> };
const expired = (me: Identity) => !(me.expires * 1000 > Date.now());
const Session = createContext<State | null>(null);
export function useSession() {
  const session = useContext(Session);
  if (!session) throw Error("Sign in first");
  return session;
}
export async function verify(account?: string, signal?: AbortSignal) {
  const me = await call("identity", { account, signal, timeout: 9000 });
  if (account && me.account !== account) throw new ApiError(401);
  return me;
}
async function identity(signal: AbortSignal) {
  const account = boundAccount();
  const prior = getPref("last-account");
  try {
    const me = await verify(account, signal);
    if (signal.aborted) return null;
    if (expired(me)) return null;
    bindAccount(me.account);
    await put("cache", `${me.account}:me`, me).catch(() => {});
    if (signal.aborted) return null;
    setPref("last-account", me.account);
    return { me, verified: true };
  } catch (error) {
    if (signal.aborted) return null;
    if (isUnauthorized(error)) {
      if (!prior || prior === account) await storeToken();
      if (signal.aborted) return null;
      bindAccount();
      if (getPref("last-account") === (account ?? prior)) setPref("last-account");
      return null;
    }
    if (prior && temporary(error)) {
      const me = await read<Identity>("cache", `${prior}:me`).catch(() => undefined);
      if (signal.aborted || (account && prior !== account) || getPref("last-account") !== prior) return null;
      if (me) {
        if (me.account !== prior || expired(me)) return null;
        bindAccount(me.account);
        return { me, verified: false };
      }
    }
    throw error;
  }
}
function closeSession() {
  // A failed refetch retains the previous query result. Release the editor
  // immediately and leave each account's local drafts in its own queue.
  void queries.cancelQueries({ queryKey: ["identity"] });
  bindAccount();
  queries.setQueryData(["identity"], null);
}
export function revalidate() {
  // The deadline protects the offline copy. Online, the same device can
  // renew that copy until the PIC signs out or the grant is revoked.
  return queries.invalidateQueries({ queryKey: ["identity"] });
}
export function SessionGate({ children }: { children: ReactNode }) {
  const t = useT();
  const auth = useQuery({
    queryKey: ["identity"],
    queryFn: ({ signal }) => identity(signal),
    staleTime: 30000,
    refetchInterval: (state) => (state.state.data?.verified === false ? 10000 : false),
  });
  const [ended, setEnded] = useState(false);
  const me = auth.data?.me;
  useEffect(() => {
    // The workspace takes over connectivity once the identity is known.
    // Before the first successful /me, recover a failed transport on return
    // without resending a login code or retrying a gateway rejection.
    if (auth.data) return;
    return onConnectivity((active) => {
      const state = queries.getQueryState(["identity"]);
      if (active && state?.data === null && getPref("last-account")) void revalidate();
      if (active && state?.status === "error" && !(state.error instanceof ApiError)) void revalidate();
    });
  }, [auth.data]);
  useEffect(() => {
    if (!me) return;
    const timer = setTimeout(() => void revalidate(), Math.max(0, me.expires * 1000 - Date.now()));
    const stop = watchPref("last-account", () => {
      if (boundAccount() === me.account && getPref("last-account") !== me.account) closeSession();
    });
    return () => {
      clearTimeout(timer);
      stop();
    };
  }, [me]);
  async function signedIn(info: SignIn) {
    await queries.cancelQueries({ queryKey: ["identity"] });
    await storeToken(info.token);
    bindAccount();
    setPref("last-account");
    queries.removeQueries({ predicate: (entry) => entry.queryKey[0] !== "identity" });
    setEnded(false);
    const result = await auth.refetch({ throwOnError: true });
    if (!result.data) throw new ApiError(401);
  }
  async function signOut() {
    if (!me) return;
    try {
      await call("logout", { account: me.account });
    } catch (e) {
      if (!isUnauthorized(e)) throw e;
    }
    await queries.cancelQueries();
    bindAccount();
    setEnded(true);
    if (getPref("last-account") === me.account) setPref("last-account");
    await storeToken();
    queries.setQueryData(["identity"], null);
    queries.removeQueries({ predicate: (entry) => entry.queryKey[0] !== "identity" });
    await removeAll("cache", `${me.account}:`).catch(() => {});
  }
  if (auth.isPending) return <Waiting label={t("Checking your session…")} />;
  if (auth.isError && !me)
    return (
      <View style={styles.center}>
        <Notice tone="fault">{problem(auth.error)}</Notice>
        <Button label={t("Try again")} onPress={() => void auth.refetch()} />
      </View>
    );
  if (!auth.data || ended) return <Login onSignIn={signedIn} />;
  if (auth.data.me.needsGuidelines)
    return (
      <Guidelines
        key={auth.data.me.account}
        account={auth.data.me.account}
        proceed={() => auth.refetch({ throwOnError: true })}
        leave={signOut}
      />
    );
  return (
    <Session.Provider key={auth.data.me.account} value={{ ...auth.data, signOut }}>
      {children}
    </Session.Provider>
  );
}
