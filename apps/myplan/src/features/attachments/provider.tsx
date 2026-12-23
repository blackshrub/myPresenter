import { createContext, type ReactNode, useContext, useEffect, useState, useSyncExternalStore } from "react";
import { View } from "react-native";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import { ArrowLeft, CaretRight, Paperclip } from "@/components/icons";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useSession } from "@/features/auth/session";
import { dateLabel, items, locked, titleOf } from "@/features/rundowns/model";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { useSharedFiles } from "@/platform/files";
import type { Snapshot } from "@/services/api/routes";
import { useHold, useUI } from "@/stores/ui";
import { Transfers } from "./transfers";

const Context = createContext<Transfers | null>(null);
export function useTransfers() {
  const uploads = useContext(Context);
  if (!uploads) throw Error("Missing upload queue");
  useSyncExternalStore(uploads.subscribe, uploads.getVersion, uploads.getVersion);
  return uploads;
}
function HoldTransfers() {
  const { jobs, imports } = useTransfers();
  useHold(imports.size > 0 || jobs.some((job) => job.step === "preparing" || job.step === "sending"));
  return null;
}
export function FilesProvider({
  booth,
  boothName,
  reachable,
  data,
  children,
}: {
  booth: string;
  boothName: string;
  data: Snapshot;
  reachable: boolean;
  children: ReactNode;
}) {
  const {
    me: { account },
  } = useSession();
  const active = useUI((s) => s.active),
    generation = useUI((s) => s.generation);
  const [uploads] = useState(() => new Transfers(account, booth, data.draftKey));
  const incoming = useSharedFiles();
  useEffect(() => {
    void uploads.start();
    return () => uploads.stop();
  }, [uploads]);
  useEffect(() => {
    uploads.connect(active && reachable, generation);
  }, [uploads, active, reachable, generation]);
  const choosing = !!incoming.files.length || incoming.error;
  return (
    <Context.Provider value={uploads}>
      <HoldTransfers />
      <View
        style={styles.fill}
        accessibilityElementsHidden={choosing}
        importantForAccessibility={choosing ? "no-hide-descendants" : "auto"}
      >
        {children}
      </View>
      {choosing && <Receive incoming={incoming} data={data} booth={boothName} />}
    </Context.Provider>
  );
}
function Receive({
  incoming,
  data,
  booth,
}: {
  incoming: ReturnType<typeof useSharedFiles>;
  data: Snapshot;
  booth: string;
}) {
  const t = useT();
  const uploads = useTransfers();
  const [exit, leave] = useSheetExit();
  const [selected, pick] = useState<string>();
  const lists = data.rundowns.filter((d) => !d.archived);
  const doc = lists.find((d) => d.id === selected);
  const isLive = !!doc && data.liveRundown === doc.id;
  const cards = doc ? items(doc).filter((card) => !locked(card)) : [];
  const [q, find] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, report] = useState("");
  const match = (v: string) => v.toLowerCase().includes(q.trim().toLowerCase());
  const showSearch = (doc ? cards : lists).length > 6 || !!q;
  const results = doc ? cards.filter((c) => match(titleOf(c, data.presentations))) : [];
  const plans = lists.filter((d) => match(d.name));
  const prompt = t(doc ? "Choose a card" : "Choose a rundown");
  async function send(item: string) {
    if (!doc || busy || isLive) return;
    setBusy(true);
    try {
      await uploads.add({ doc: doc.id, item, tab: "rundowns" }, incoming.files);
      leave(incoming.clear);
    } catch (e) {
      report(problem(e));
    } finally {
      setBusy(false);
    }
  }
  return (
    <Sheet exitRef={exit} title={t("Attach shared files")} onDismiss={incoming.clear} locked={busy}>
      <Text variant="label">{booth}</Text>
      {incoming.files.map((file) => (
        <View key={file.id} style={styles.row}>
          <Paperclip />
          <Text style={styles.fill}>{file.name}</Text>
        </View>
      ))}
      {incoming.error ? (
        <Notice tone="fault">
          {t("myPlan could not read the shared file. Choose the original from Files on the card.")}
        </Notice>
      ) : (
        <>
          {doc && (
            <Button
              label={doc.name}
              icon={ArrowLeft}
              onPress={() => {
                pick(undefined);
                find("");
              }}
            />
          )}
          {isLive ? (
            <Notice tone="wait">{t("This rundown is Live. Wait until the operator ends Live.")}</Notice>
          ) : showSearch ? (
            <Field label={prompt} placeholder={t("Search titles")} value={q} onChangeText={find} />
          ) : (
            <Text variant="label">{prompt}</Text>
          )}
          {!isLive && !(doc ? results : plans).length && (
            <Text muted>
              {q
                ? t("No matches. Try a different search.")
                : t(doc ? "No available cards." : "No available rundowns.")}
            </Text>
          )}
          {!!error && <Notice tone="fault">{error}</Notice>}
          {isLive
            ? null
            : doc
              ? results.map((card) => {
                  const title = titleOf(card, data.presentations);
                  return (
                    <Row
                      label={t("Attach to {{name}}", { name: title })}
                      key={card.id}
                      disabled={busy}
                      onPress={() => void send(card.id)}
                    >
                      <Text variant="label" style={styles.fill}>
                        {title}
                      </Text>
                      <Text>{t("Attach")}</Text>
                    </Row>
                  );
                })
              : plans.map((d) => (
                  <Row
                    label={t("Choose rundown {{name}}", { name: d.name })}
                    disabled={data.liveRundown === d.id}
                    key={d.id}
                    onPress={() => {
                      pick(d.id);
                      find("");
                    }}
                  >
                    <View style={styles.fill}>
                      <Text variant="label">{d.name}</Text>
                      {!!d.date && (
                        <Text variant="small" muted>
                          {dateLabel(d.date)}
                        </Text>
                      )}
                      {data.liveRundown === d.id && <Text variant="small">{t("Live · Editing locked")}</Text>}
                    </View>
                    <CaretRight />
                  </Row>
                ))}
        </>
      )}
    </Sheet>
  );
}
