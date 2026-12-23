import { useQuery } from "@tanstack/react-query";
import { useEffect, useRef, useState } from "react";
import { View } from "react-native";
import { Choices } from "@/components/choices";
import { Button, Field, Notice, Row, Switch, styles, Text } from "@/components/controls";
import { CaretDown, Check, MagnifyingGlass } from "@/components/icons";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useBooth } from "@/features/booths/workspace";
import { assign, usePlan } from "@/features/rundowns/edit";
import { withItem } from "@/features/rundowns/model";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { getPref, setPref } from "@/platform/preferences";
import { call } from "@/services/api/client";
import type { Passage, PassageSource, Presentation, Scripture, Verse } from "@/services/api/routes";
import { Slides } from "./preview";

export function BibleSearch({
  onSelect,
  close,
  initial = "",
}: {
  onSelect: (presentation: Presentation) => void;
  close: () => void;
  initial?: string;
}) {
  const { booth, data, reload } = useBooth();
  const t = useT();
  const versions = useQuery({
    queryKey: ["bibles", data.draftKey, data.confirmed, data.epoch],
    queryFn: ({ signal }) => call("bibles", { path: { id: booth.id }, signal }),
  });
  const [version, change] = useState(() => getPref("bible") ?? "TB");
  const bible =
    versions.data?.find((v) => v.abbreviation === version) ??
    versions.data?.find((v) => v.abbreviation === "TB") ??
    versions.data?.[0];
  const [expanded, expand] = useState(false);
  const [settings, options] = useState(false);
  const [text, set] = useState(initial);
  const [error, warn] = useState("");
  const [hits, list] = useState<Verse[]>();
  const [passage, preview] = useState<Passage & PassageSource>();
  const [busy, setBusy] = useState(false);
  const [exit, leave] = useSheetExit();
  const [saving, lock] = useState(false);
  const request = useRef<AbortController | null>(null);
  useEffect(() => () => request.current?.abort(), []);
  function reset() {
    request.current?.abort();
    setBusy(false);
    preview(undefined);
    warn("");
    list(undefined);
  }
  async function search(query = text.trim(), params: Partial<Scripture> = {}) {
    if (!bible || !query || saving) return;
    request.current?.abort();
    const next = new AbortController();
    request.current = next;
    setBusy(true);
    warn("");
    const body = {
      bible: bible.abbreviation,
      query,
      slideParts: passage?.slideParts ?? 0,
      verseNumbers: passage?.verseNumbers ?? true,
      ...params,
    };
    try {
      const result = await call("scripture", { path: { id: booth.id }, body, signal: next.signal });
      if (next.signal.aborted) return;
      if ("hits" in result) {
        list(result.hits);
        preview(undefined);
      }
      if ("preparation" in result) preview({ ...result, ...body });
    } catch (e) {
      if (!next.signal.aborted) {
        warn(problem(e));
        preview(undefined);
      }
    } finally {
      if (!next.signal.aborted) setBusy(false);
    }
  }
  async function save() {
    if (!passage || busy || saving) return;
    const { query, verseNumbers, bible, slideParts, preparation } = passage;
    lock(true);
    try {
      const result =
        passage.existing ??
        (await call("scripture", {
          path: { id: booth.id },
          body: { query, verseNumbers, bible, slideParts, preparation, save: true },
        }));
      if (!("id" in result)) throw Error();
      await reload();
      leave(() => onSelect(result));
    } catch (e) {
      warn(problem(e));
    } finally {
      lock(false);
    }
  }
  return (
    <Sheet exitRef={exit} title={t("Choose passage")} onDismiss={close} locked={saving} wide>
      <Field
        label={t("Reference or words")}
        selectTextOnFocus
        value={text}
        editable={!saving}
        onChangeText={(input) => {
          set(input);
          reset();
        }}
        placeholder="Yohanes 3:16–18"
        returnKeyType="search"
        onSubmitEditing={() => void search()}
      />
      {versions.isError ? (
        <Notice
          tone="fault"
          action={<Button label={t("Try again")} onPress={() => void versions.refetch()} />}
        >
          {problem(versions.error)}
        </Notice>
      ) : !bible ? (
        <Text muted>
          {t(
            versions.isPending
              ? "Loading translations…"
              : "No translations are available. Ask the operator to check the Bibles in myPresenter.",
          )}
        </Text>
      ) : (
        <>
          <View style={styles.wrap}>
            <Button
              end={CaretDown}
              label={bible.abbreviation}
              accessibilityState={{ expanded }}
              onPress={() => expand(!expanded)}
              disabled={saving}
            />
            <Button
              icon={MagnifyingGlass}
              tone={passage ? "quiet" : "primary"}
              label={t("Search Bible")}
              disabled={!text.trim() || saving}
              busy={busy}
              onPress={() => void search()}
            />
          </View>
          {expanded &&
            versions.data?.map((v) => (
              <Row
                key={v.abbreviation}
                label={v.name}
                selected={v === bible}
                onPress={() => {
                  reset();
                  change(v.abbreviation);
                  setPref("bible", v.abbreviation);
                  expand(false);
                }}
              >
                <Text style={styles.fill}>
                  {v.abbreviation} · {v.name}
                </Text>
                {v === bible && <Check />}
              </Row>
            ))}
          {!!bible.books && bible.books < 66 && (
            <Notice>
              {t("{{name}} has {{count}} books.", { name: bible.name, count: bible.books })}
              {bible.books === 27 ? ` ${t("Select TB for the Old Testament.")}` : ""}
            </Notice>
          )}
        </>
      )}
      {error && <Notice tone="fault">{error}</Notice>}
      {passage ? (
        <View style={styles.stack}>
          <Text variant="heading">{passage.title}</Text>
          <Slides
            key={passage.preparation}
            screens={passage.screens}
            slides={passage.slides}
            source={{
              passage: {
                query: passage.query,
                verseNumbers: passage.verseNumbers,
                preparation: passage.preparation,
                bible: passage.bible,
                slideParts: passage.slideParts,
              },
            }}
          />
          {!data.confirmed && !passage.slideParts && (
            <Text variant="small" muted>
              {t("myPresenter will fit the verses to the booth screens when it connects.")}
            </Text>
          )}
          <Button
            end={CaretDown}
            label={t("Verse layout and numbers")}
            accessibilityState={{ expanded: settings }}
            disabled={saving}
            tone="quiet"
            onPress={() => options(!settings)}
          />
          {settings && (
            <>
              <Choices
                label={t("Slides per verse")}
                value={String(passage.slideParts)}
                options={[
                  { id: "0", label: t("Fit to screens") },
                  { id: "2", label: t("2 slides") },
                  { id: "3", label: t("3 slides") },
                ]}
                disabled={busy || saving}
                onChange={(count) => void search(passage.query, { slideParts: Number(count) })}
              />
              <View style={styles.between}>
                <Text>{t("Show verse numbers")}</Text>
                <Switch
                  accessibilityLabel={t("Show verse numbers")}
                  disabled={busy || saving}
                  value={passage.verseNumbers}
                  onValueChange={(verseNumbers) => void search(passage.query, { verseNumbers })}
                />
              </View>
            </>
          )}
          <Button
            tone="primary"
            label={t(passage.existing ? "Use this passage" : "Save and use passage")}
            busy={saving}
            disabled={busy}
            onPress={() => void save()}
          />
          {!!hits?.length && <Button label={t("Back to verses")} onPress={() => preview(undefined)} />}
        </View>
      ) : (
        hits?.map((v) => (
          <Row key={v.reference} label={v.label} onPress={() => void search(v.reference)}>
            <View style={styles.fill}>
              <Text variant="label">{v.label}</Text>
              <Text>{v.text}</Text>
            </View>
          </Row>
        ))
      )}
      {hits?.length === 0 && <Text muted>{t("No matches. Try a different search.")}</Text>}
    </Sheet>
  );
}
export function LinkPassage() {
  const { active, data, doc, edit, show } = usePlan();
  const close = () => show("");
  if (!active) return null;
  return (
    <BibleSearch
      initial={active.placeholder && /\d/.test(active.placeholder) ? active.placeholder : ""}
      close={close}
      onSelect={(value) => {
        edit(withItem(doc, active.id, (i) => assign(i, data.presentations, value)));
        close();
      }}
    />
  );
}
