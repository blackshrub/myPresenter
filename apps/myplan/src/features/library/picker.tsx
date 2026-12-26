import { useQuery } from "@tanstack/react-query";
import { type ReactNode, useEffect, useState } from "react";
import { View } from "react-native";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import { Check, Eye, Plus } from "@/components/icons";
import { Sheet } from "@/components/sheet";
import { boothName, useBooth } from "@/features/booths/workspace";
import { assign, usePlan } from "@/features/rundowns/edit";
import {
  canChangeLink,
  categories,
  categoryOf,
  type LibraryCategory,
  libraryKey,
  withItem,
} from "@/features/rundowns/model";
import { useT } from "@/i18n";
import { focusAction } from "@/platform/focus";
import { feedback } from "@/platform/haptics";
import { call } from "@/services/api/client";
import type { Language, Presentation } from "@/services/api/routes";
import { guess } from "./lyric-lines";
import { DownloadOriginal } from "./original";
import { Preview } from "./preview";

export function LibraryPicker({
  category,
  selected,
  onPick,
  close,
  create,
  emptyAction,
}: {
  category: LibraryCategory;
  selected?: string;
  onPick: (pick?: Presentation, order?: string[], language?: Language) => void;
  close: () => void;
  create?: () => void;
  emptyAction?: ReactNode;
}) {
  const { data, booth, reachable } = useBooth();
  const t = useT();
  const [query, set] = useState("");
  const [term, search] = useState("");
  const [preview, inspect] = useState<Presentation>();
  const [limit, more] = useState(20);
  const text = query.trim();
  useEffect(() => {
    const timer = setTimeout(() => search(text), 320);
    return () => clearTimeout(timer);
  }, [text]);
  const available = data.presentations.filter((p) => libraryKey(p.library) === category);
  const saved = reachable && !data.confirmed && available.some((p) => p.savedSlides);
  const supported = reachable && data.confirmed && data.features.includes("librarySearch");
  const full = (supported || saved) && text.length >= 2;
  const {
    isFetching,
    isError,
    data: matches,
  } = useQuery({
    queryKey: ["library", data.draftKey, data.epoch, saved ? data.checkedAt : "booth", term],
    enabled: full && term === text,
    queryFn: ({ signal }) => call("searchLibrary", { path: { id: booth.id }, body: { query: term }, signal }),
  });
  const searching = full && (term !== text || isFetching);
  const hits = new Map((full && term === text ? (matches ?? []) : []).map((row) => [row.id, row]));
  const needle = text.toLowerCase();
  const options = needle
    ? available.filter((p) => p.name.toLowerCase().includes(needle) || hits.has(p.id))
    : available;
  const song = category === "Song";
  const type = categories.find((option) => option.id === category);
  function select(item: Presentation) {
    if (item.id !== selected) feedback("select");
    onPick(
      item,
      undefined,
      song ? guess(hits.get(item.id)?.line || item.name, data.planProtocol) : undefined,
    );
  }
  if (preview)
    return (
      <Sheet
        step="preview"
        title={preview.name}
        context={t("Preview")}
        wide
        onBack={() => inspect(undefined)}
        onDismiss={close}
      >
        <Preview item={preview.id} />
        <Button
          label={t(
            song
              ? "Use this song"
              : category === "Ayat"
                ? "Use this passage"
                : category === "Liturgi"
                  ? "Use this liturgy"
                  : "Use these slides",
          )}
          tone="primary"
          onPress={() => select(preview)}
        />
      </Sheet>
    );
  return (
    <Sheet step="library" title={t("Booth library")} onDismiss={close}>
      <Text variant="small" muted>
        {boothName(booth)} · {t(type?.label ?? "Library")}
      </Text>
      {!!available.length && (
        <Field
          testID="library-query"
          label={t(
            !supported && !saved
              ? "Search titles"
              : song
                ? saved
                  ? "Search titles and saved lyrics"
                  : "Search titles and lyrics"
                : "Search titles and slide text",
          )}
          onChangeText={(v) => {
            more(20);
            set(v);
          }}
          value={query}
        />
      )}
      {searching && !options.length && (
        <Text muted accessibilityLiveRegion="polite">
          {t("Searching slides…")}
        </Text>
      )}
      {full && isError && (
        <Notice tone="wait">{t("Slide search is unavailable. Results match titles only.")}</Notice>
      )}
      {selected && <Button label={t("Remove link")} onPress={() => onPick()} tone="quiet" />}
      {options.slice(0, limit).map((p) => (
        <View key={p.id} style={styles.row}>
          <Row
            selected={p.id === selected}
            label={p.name}
            accessibilityHint={hits.get(p.id)?.line}
            style={{ flex: 1 }}
            disabled={p.syncing}
            onPress={() => select(p)}
          >
            <View style={styles.fill}>
              <Text variant="label">{p.name}</Text>
              {!!hits.get(p.id)?.line && (
                <Text variant="small" muted>
                  {hits.get(p.id)?.line}
                </Text>
              )}
              {(p.syncing || p.queued) && (
                <Text variant="small" muted>
                  {t(p.libraryIssue ? "Transfer paused" : "Waiting for the booth")}
                </Text>
              )}
            </View>
            {p.id === selected && <Check size={18} />}
          </Row>
          {p.original && <DownloadOriginal file={p.original} />}
          {reachable && (data.confirmed || p.savedSlides) && !p.syncing && (
            <Button
              label={t("Preview {{title}}", { title: p.name })}
              icon={Eye}
              onlyIcon
              tone="quiet"
              onPress={() => inspect(p)}
            />
          )}
        </View>
      ))}
      {options.length > limit && <Button label={t("Show more")} onPress={() => more(limit + 20)} />}
      {!options.length && !searching && (
        <>
          <Text muted>
            {t(
              available.length
                ? "No matches. Try a different search."
                : "No items of this type in the booth library.",
            )}
          </Text>
          {!available.length && emptyAction}
          {!!text && (
            <Button
              label={t("Clear search")}
              onPress={() => {
                set("");
                focusAction("library-query", true);
              }}
            />
          )}
        </>
      )}
      {!!create && song && <Button label={t("Add lyrics")} icon={Plus} onPress={create} />}
    </Sheet>
  );
}
export function Assign() {
  const t = useT();
  const { active, doc, data, show, edit, switchPane, leavePanel } = usePlan();
  const category = active && categoryOf(active, data.presentations);
  if (!active || !category || !canChangeLink(active)) return null;
  return (
    <LibraryPicker
      category={category.id}
      selected={active.presentation?.presentationId}
      close={() => show("")}
      emptyAction={
        category.id === "PPT" &&
        active.placeholder !== undefined && (
          <Button
            label={t("Upload or import files")}
            onPress={() =>
              leavePanel(() => {
                show("");
                switchPane("materials");
                focusAction("attach", true);
              })
            }
          />
        )
      }
      create={!active.presentation ? () => show("lyrics") : undefined}
      onPick={(choice, _, language) => {
        edit(
          withItem(doc, active.id, (item) =>
            assign(
              item,
              data.presentations,
              choice,
              undefined,
              (data.planProtocol ?? 0) >= 42 && data.planCategories
                ? item.sungLanguage || language
                : undefined,
            ),
          ),
        );
        show("");
      }}
    />
  );
}
