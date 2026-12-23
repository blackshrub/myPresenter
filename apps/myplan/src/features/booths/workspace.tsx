import { useQuery } from "@tanstack/react-query";
import { useRouter } from "expo-router";
import { createContext, type ReactNode, useContext, useState } from "react";
import { ScrollView, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { Button, Field, Mark, Notice, Row, styles, Text, Waiting } from "@/components/controls";
import {
  CaretDown,
  Check,
  CheckCircle,
  Monitor,
  PencilSimple,
  Plus,
  SignOut,
  WarningCircle,
} from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Navigation } from "@/components/navigation";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { put, read } from "@/platform/offline";
import { getPref, setPref } from "@/platform/preferences";
import { Tabs } from "@/platform/tabs";
import { call, isUnauthorized, temporary } from "@/services/api/client";
import type { Booth, Snapshot } from "@/services/api/routes";
import { usePresence, useSnapshot } from "@/services/sync/connection";
import { Drafts } from "@/services/sync/workspace";
import { useUI } from "@/stores/ui";
import { color } from "@/theme/tokens";
import { FilesProvider } from "../attachments/provider";
import { queries, revalidate, useSession } from "../auth/session";
import { Pair } from "./pair";

interface BoothState {
  booth: Booth;
  data: Snapshot;
  reachable: boolean;
  storage: boolean;
  broadcast: string;
  reload: () => Promise<unknown>;
}
const Active = createContext<BoothState | null>(null);
export function useBooth() {
  const state = useContext(Active);
  if (!state) throw Error("Choose a booth first");
  return state;
}
export function boothName(booth: Booth) {
  return booth.alias || booth.name;
}
export function BoothButton({
  onOpen,
  compact = false,
}: {
  onOpen?: (open: () => void) => void;
  compact?: boolean;
}) {
  const { booth, reachable, data } = useBooth();
  const t = useT();
  const show = useUI((s) => s.show);
  const state = !reachable ? t("Device offline") : data.confirmed ? t("Booth online") : t("Booth offline");
  const label = `${t("Choose booth")}, ${boothName(booth)}, ${state}`;
  if (compact)
    return (
      <Row
        label={label}
        onPress={() => show("booth")}
        style={{
          alignSelf: "flex-start",
          maxWidth: "100%",
          paddingHorizontal: 6,
          paddingVertical: 5,
          gap: 6,
          minHeight: 44,
        }}
      >
        <View>
          {!reachable ? (
            <WarningCircle weight="fill" color={color.wait} size={16} />
          ) : data.confirmed ? (
            <CheckCircle weight="fill" color={color.good} size={16} />
          ) : (
            <Monitor color={color.muted} size={16} />
          )}
        </View>
        <Text muted variant="label">
          {boothName(booth)}
        </Text>
        <View>
          <CaretDown size={13} color={color.muted} />
        </View>
      </Row>
    );
  return (
    <Row
      label={label}
      onPress={() => {
        if (onOpen) onOpen(() => show("booth"));
        else show("booth");
      }}
      style={{ gap: 10 }}
    >
      <Monitor size={20} />
      <View style={styles.fill}>
        <Text variant="label">{boothName(booth)}</Text>
        <Text variant="caption" tone={!reachable ? color.wait : data.confirmed ? color.good : color.muted}>
          {state}
        </Text>
      </View>
      <CaretDown size={15} />
    </Row>
  );
}

function Frame({ state }: { state: BoothState }) {
  const { rail } = useLayout();
  return (
    <Active.Provider value={state}>
      <Drafts
        key={state.data.draftKey}
        scope={state.data.draftKey}
        booth={state.booth.id}
        reachable={state.reachable}
      >
        <FilesProvider
          data={state.data}
          booth={state.booth.id}
          boothName={boothName(state.booth)}
          reachable={state.reachable}
        >
          <SafeAreaView
            edges={["top", "left", "right"]}
            style={[styles.fill, { backgroundColor: color.page, flexDirection: "row" }]}
          >
            {rail && (
              <ScrollView
                style={{
                  width: 242,
                  flexGrow: 0,
                  backgroundColor: color.panel,
                  borderRightWidth: 1,
                  borderColor: color.line,
                }}
                contentContainerStyle={{
                  flexGrow: 1,
                  paddingHorizontal: 13,
                  paddingVertical: 20,
                  gap: 22,
                }}
              >
                <View style={{ paddingHorizontal: 12 }}>
                  <Mark />
                </View>
                <BoothButton />
                <View style={styles.line} />
                <Navigation rail />
              </ScrollView>
            )}
            <View style={styles.fill}>
              <Tabs rail={rail} />
            </View>
          </SafeAreaView>
        </FilesProvider>
      </Drafts>
    </Active.Provider>
  );
}
function Connected({ booth }: { booth: Booth }) {
  const { query, reachable, broadcast, storage } = useSnapshot(booth);
  const t = useT();
  const show = useUI((s) => s.show);
  if (query.isPending) return <Waiting label={t("Loading your rundowns…")} />;
  if (query.isError || !query.data)
    return (
      <View style={styles.center}>
        <Notice tone="fault">{problem(query.error)}</Notice>
        <Button onPress={() => void query.refetch()} label={t("Try again")} />
        <Button tone="quiet" onPress={() => show("booth")} label={t("Choose booth")} />
      </View>
    );
  return <Frame state={{ booth, data: query.data, reachable, storage, broadcast, reload: query.refetch }} />;
}
function Centered({ children }: { children: ReactNode }) {
  return (
    <SafeAreaView style={[styles.fill, { backgroundColor: color.page }]}>
      <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{ flexGrow: 1 }}>
        <View style={styles.center}>
          <View style={{ width: "100%", maxWidth: 410, gap: 24 }}>
            <Mark />
            {children}
          </View>
        </View>
      </ScrollView>
    </SafeAreaView>
  );
}

export function Workspace() {
  usePresence();
  const {
    me: { account },
    signOut,
    verified,
  } = useSession();
  const t = useT();
  const router = useRouter();
  const key = `${account}:booths`;
  const [id, setId] = useState(() => getPref(key));
  const [alias, setAlias] = useState("");
  const [renaming, setRenaming] = useState<Booth>();
  const [error, setError] = useState("");
  const [exit, leave] = useSheetExit();
  const [busy, setBusy] = useState(false);
  const panel = useUI((s) => s.panel);
  const show = useUI((s) => s.show);
  const list = useQuery({
    queryKey: ["booths", account],
    queryFn: async ({ signal }) => {
      try {
        const booths = await call("booths", { signal, account });
        await put("cache", key, booths).catch(() => {});
        return booths;
      } catch (error) {
        if (isUnauthorized(error)) void revalidate();
        if (temporary(error)) {
          const cached = await read<Booth[]>("cache", key).catch(() => undefined);
          if (cached) return cached;
        }
        throw error;
      }
    },
  });
  const booths = list.data ?? [];
  const current =
    booths.find((b) => b.enabled && b.id === id) ??
    (booths.length === 1 && booths[0].enabled ? booths[0] : undefined);
  function update(next: Booth[]) {
    queries.setQueryData(["booths", account], next);
    void put("cache", key, next).catch(() => {});
  }
  function pick(next: Booth[], name: string) {
    leave(() => {
      update(next);
      if (current && current.id !== name) router.replace("/rundowns");
      setPref(key, name);
      setId(name);
      show("");
      setError("");
    });
  }
  async function rename() {
    if (!renaming) return;
    setBusy(true);
    try {
      update(await call("rename", { path: { id: renaming.id }, body: { alias } }));
      show("booth");
    } catch (e) {
      setError(problem(e));
    } finally {
      setBusy(false);
    }
  }
  const choices = (
    <View style={styles.tight}>
      {booths.map((b) => (
        <View style={styles.row} key={b.id}>
          <Row
            style={{ flex: 1 }}
            label={boothName(b)}
            disabled={!b.enabled}
            selected={b.id === current?.id}
            onPress={() => pick(booths, b.id)}
          >
            <View style={styles.fill}>
              <Text variant="label">{boothName(b)}</Text>
              <Text variant="small" muted>
                {!b.enabled ? t("Access off") : b.online ? t("Booth online") : t("Booth offline")}
                {b.alias ? ` · ${b.name}` : ""}
              </Text>
            </View>
            {b.id === current?.id && <Check size={18} />}
          </Row>
          <Button
            icon={PencilSimple}
            label={`${t("Rename booth")} ${boothName(b)}`}
            onlyIcon
            tone="quiet"
            onPress={() => {
              setError("");
              setRenaming(b);
              setAlias(b.alias ?? "");
              show("rename");
            }}
          />
        </View>
      ))}
      <Button
        icon={Plus}
        label={t("Connect another booth")}
        onPress={() => show("pair")}
        disabled={!verified}
      />
    </View>
  );
  if (list.isPending) return <Waiting label={t("Loading booths…")} />;
  return (
    <>
      {current ? (
        <Connected booth={current} key={current.id} />
      ) : (
        <Centered>
          <Text variant="title">{booths.length ? t("Choose booth") : t("Connect a booth")}</Text>
          {list.isError ? (
            <Notice
              tone="fault"
              action={<Button label={t("Try again")} onPress={() => void list.refetch()} />}
            >
              {problem(list.error)}
            </Notice>
          ) : booths.length ? (
            choices
          ) : (
            <Pair onPair={pick} />
          )}
          {error ? <Notice tone="fault">{error}</Notice> : null}
          <Button
            tone="quiet"
            icon={SignOut}
            onPress={() => void signOut().catch((e) => setError(problem(e)))}
            label={t("Sign out")}
          />
        </Centered>
      )}
      {!!panel && (
        <Sheet
          exitRef={exit}
          step={panel}
          title={
            panel === "pair"
              ? t("Connect a booth")
              : panel === "rename"
                ? t("Rename booth")
                : t("Choose booth")
          }
          onDismiss={() => show("")}
          locked={busy}
        >
          {panel === "pair" ? (
            <Pair onPair={pick} />
          ) : panel === "rename" ? (
            <>
              <Field
                wrapValue
                label={t("Booth name")}
                helper={t("Only you see this name.")}
                value={alias}
                onChangeText={setAlias}
                placeholder={renaming?.name}
                maxLength={80}
                onSubmitEditing={() => void rename()}
              />
              {error ? <Notice tone="fault">{error}</Notice> : null}
              <Button label={t("Save name")} tone="primary" busy={busy} onPress={() => void rename()} />
            </>
          ) : (
            choices
          )}
        </Sheet>
      )}
    </>
  );
}
