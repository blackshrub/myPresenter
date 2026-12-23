import { Checkbox, Host } from "@expo/ui";
import { useEffect, useState } from "react";
import { View } from "react-native";
import { Choices } from "@/components/choices";
import { Button, Notice, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { FormatMark } from "@/components/format-mark";
import { CaretDown, FileArrowDown, Printer } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { shareFile } from "@/platform/files";
import { focusAction } from "@/platform/focus";
import { usePrint } from "@/platform/print";
import { call } from "@/services/api/client";
import type { LibrarySlides } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { SongPosition } from "../library/song-position";
import { usePlan } from "./edit";
import { canReadSlides, itemType } from "./model";
import { exportName, type Proof, printDocument, proof, sheetCsv } from "./printout";

function Preview({ value: p }: { value: Proof }) {
  const t = useT();
  const lyrics = p.segments.flatMap((s) => s.cards.filter((c) => c.sections.length));
  return (
    <View
      accessibilityLabel={t("Print preview")}
      testID="print-preview"
      style={{
        gap: 9,
        padding: 16,
        borderRadius: 8,
        borderColor: color.edge,
        borderWidth: 1,
      }}
    >
      <View style={styles.wrap}>
        <Text variant="caption" muted>
          myPlan · {p.name}
        </Text>
        <Text variant="caption" muted>
          {p.status}
        </Text>
      </View>
      <View style={styles.line} />
      <Text variant="heading">{p.title}</Text>
      <Text variant="small">{p.when}</Text>
      {!!p.note && (
        <Text variant="caption" muted>
          {p.note}
        </Text>
      )}
      {p.segments.map((s) => (
        <View key={s.id} style={styles.tight}>
          <View style={[styles.wrap, { padding: 6, backgroundColor: color.panel }]}>
            <Text variant="label">{s.name}</Text>
            {!!s.timer && (
              <Text variant="small" muted>
                {s.timer}
              </Text>
            )}
          </View>
          {!s.cards.length && <Text muted>{t("No cards")}</Text>}
          {s.cards.map((c) => (
            <View key={c.id} style={{ gap: 4 }}>
              <View style={styles.wrap}>
                {!p.template && (
                  <Text variant="caption" muted>
                    {c.start}
                  </Text>
                )}
                <Text variant="label">{c.title}</Text>
                <Text variant="caption" muted>
                  {[c.category, c.duration].filter(Boolean).join(" · ")}
                </Text>
              </View>
              {c.details.map(([key, v], i) => (
                // biome-ignore lint/suspicious/noArrayIndexKey: Printed rows are static and may repeat verbatim.
                <Text key={key + i} variant="small">
                  <Text variant="caption" muted>
                    {key} ·{" "}
                  </Text>
                  {v}
                </Text>
              ))}
              <View style={styles.line} />
            </View>
          ))}
        </View>
      ))}
      {!!lyrics.length && <Text variant="subheading">{t("Song lyrics")}</Text>}
      {lyrics.map((c) => (
        <View key={c.id} style={styles.tight}>
          <Text variant="label">{c.title}</Text>
          {c.sections.map((s, i) => (
            // biome-ignore lint/suspicious/noArrayIndexKey: Each occurrence of a repeated chorus has its own number.
            <View key={s.name + i}>
              <View style={styles.row}>
                <SongPosition value={i + 1} />
                <Text variant="label">{s.name}</Text>
              </View>
              <Text variant="small">
                {s.slides.map((v) => v.text || t("This slide has no text.")).join("\n\n")}
              </Text>
            </View>
          ))}
        </View>
      ))}
    </View>
  );
}
export function PrintPanel() {
  const t = useT();
  const { compact, width, scale } = useLayout();
  const { data, doc, tab, booth, job, pending, cards, reachable } = usePlan();
  const [layout, change] = useState<"summary" | "details">("details");
  const [lyrics, include] = useState(false);
  const [attempt, retry] = useState(0);
  const [error, fail] = useState("");
  const [exit, leave] = useSheetExit();
  const [exporting, setExport] = useState(false);
  const [preparing, wait] = useState<"print" | "pdf" | "csv">();
  const saving = !!preparing;
  const detailed = layout === "details";
  const online = reachable && data.confirmed;
  const songIds = Array.from(
    new Set(
      cards.flatMap((c) =>
        c.presentation?.presentationId && itemType(c, data.presentations) === "song"
          ? [c.presentation.presentationId]
          : [],
      ),
    ),
  );
  const revisions = new Map(data.presentations.map((p) => [p.id, p.revision]));
  const readable = songIds.filter((id) => reachable && canReadSlides(data, id));
  const key = JSON.stringify([booth.id, data.epoch, attempt, readable.map((id) => [id, revisions.get(id)])]);
  const [loaded, set] = useState<{ key: string; songs: Map<string, LibrarySlides>; done: number }>();
  const cache = loaded?.key === key ? loaded : undefined;
  const songs = cache?.songs ?? new Map<string, LibrarySlides>();
  const done = cache?.done ?? 0;
  const busy = detailed && done < readable.length;
  // Read one unique song at a time. A repeated chorus and a second card
  // for the same song use the same text but retain their own playing order.
  useEffect(() => {
    if (!busy) return;
    const controller = new AbortController();
    const { signal } = controller;
    const [id, , , ids] = JSON.parse(key) as [string, unknown, number, [string, string][]];
    async function run() {
      const songs = new Map<string, LibrarySlides>();
      for (const [idx, [item]] of ids.entries()) {
        try {
          const song = await call("libraryPreview", { path: { id, item }, signal });
          if (signal.aborted) return;
          songs.set(item, song);
        } catch {
          if (signal.aborted) return;
        }
        set({ key, songs: new Map(songs), done: idx + 1 });
      }
    }
    void run();
    return () => controller.abort();
  }, [key, busy]);
  const template = tab === "templates";
  const output = proof(doc, data, {
    template,
    online,
    detailed,
    lyrics,
    songs,
    dirty: !!job,
    pending: !!pending,
  });
  const handle = usePrint(() => printDocument(output), busy);
  const name = exportName(doc.name);
  const csv = () => shareFile(sheetCsv(doc, data, template, detailed), `${name}.csv`, "text/csv");
  function closeExport() {
    fail("");
    setExport(false);
    focusAction("open-export", true);
  }
  async function run(kind: NonNullable<typeof preparing>, action: () => Promise<void>) {
    if (saving) return;
    wait(kind);
    fail("");
    try {
      await action();
      if (exporting) leave(closeExport);
    } catch {
      focusAction(`prepare-${kind}`);
      fail(
        t(
          kind === "print"
            ? "Could not start printing. Try again."
            : "Could not prepare the file. Try again.",
        ),
      );
    } finally {
      wait(undefined);
    }
  }
  return (
    <>
      <View style={styles.wrap}>
        <Choices
          fill={compact}
          label={t("Print layout")}
          value={layout}
          onChange={change}
          options={[
            { id: "summary", label: t("Summary") },
            { id: "details", label: t("Detailed") },
          ]}
        />
        {detailed && !!songIds.length && (
          <Host matchContents colorScheme="light" style={{ minHeight: 40, justifyContent: "center" }}>
            <Checkbox
              testID="print-lyrics"
              value={lyrics}
              onValueChange={include}
              label={t("Include song lyrics")}
            />
          </Host>
        )}
      </View>
      {busy ? (
        <Text accessibilityLiveRegion="polite" muted variant="small">
          {t("Getting song order · {{done}} of {{total}}", { done, total: readable.length })}
        </Text>
      ) : detailed && output.missing ? (
        <Notice
          tone="wait"
          action={
            readable.length > 0 ? (
              <Button small label={t("Try again")} onPress={() => retry(attempt + 1)} />
            ) : undefined
          }
        >
          {t("Cards without a song order · {{count}}. Each is marked on the printout.", {
            count: output.missing,
          })}
        </Notice>
      ) : (
        <Text muted variant="small">
          {t(
            detailed
              ? "Includes notes, cues, song order and file names."
              : template
                ? "Includes card durations and order."
                : "Includes start times, durations and the rundown.",
          )}{" "}
          {detailed && lyrics && songIds.length ? t("The lyrics start on a new page.") : ""}
        </Text>
      )}
      {!!job && <Notice tone="wait">{t("Printout includes unsaved changes")}</Notice>}
      <View style={[styles.wrap, width < 310 * scale && { alignItems: "stretch", flexDirection: "column" }]}>
        <Button
          style={compact ? styles.grow : undefined}
          testID="prepare-print"
          label={t("Print")}
          tone="primary"
          icon={Printer}
          disabled={busy || saving}
          busy={preparing === "print"}
          onPress={() => void run("print", handle.print)}
        />
        <Button
          style={compact ? styles.grow : undefined}
          testID="open-export"
          label={t("Export")}
          tone="quiet"
          icon={FileArrowDown}
          end={CaretDown}
          disabled={saving || exporting}
          onPress={() => {
            fail("");
            setExport(true);
          }}
        />
      </View>
      {exporting && (
        <Sheet exitRef={exit} title={t("Export")} locked={saving} onDismiss={closeExport}>
          <View style={{ gap: 2 }}>
            <DetailAction
              testID="prepare-pdf"
              label={t(preparing === "pdf" ? "Preparing PDF…" : "Export PDF")}
              hint={handle.systemPdf ? t("Choose Save as PDF in the print dialog.") : undefined}
              leading={<FormatMark kind="pdf" />}
              direct
              disabled={busy || saving}
              action={() => void run("pdf", () => handle.pdf(name))}
            />
            <DetailAction
              icon={FileArrowDown}
              direct
              testID="prepare-csv"
              label={t(preparing === "csv" ? "Preparing CSV…" : "Export CSV")}
              disabled={saving}
              action={() => void run("csv", csv)}
            />
          </View>
          {!!error && <Notice tone="fault">{error}</Notice>}
        </Sheet>
      )}
      {!!error && !exporting && <Notice tone="fault">{error}</Notice>}
      <Preview value={output} />
    </>
  );
}
