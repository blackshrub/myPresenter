import { useQuery } from "@tanstack/react-query";
import * as Clipboard from "expo-clipboard";
import { useEffect, useImperativeHandle, useLayoutEffect, useMemo, useRef, useState } from "react";
import { Keyboard, StyleSheet, type TextInput, View } from "react-native";
import Animated, { FadeIn, FadeOut } from "react-native-reanimated";
import { BusyMark } from "@/components/brand";
import { Choices } from "@/components/choices";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import {
  ArrowLeft,
  CaretDown,
  Check,
  CheckCircle,
  Clock,
  Copy,
  DotsThree,
  Globe,
  MusicNote,
  PencilLine,
  PencilSimple,
  Plus,
  Rows,
  Trash,
  WarningCircle,
} from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Disclosure, Reveal } from "@/components/motion";
import { Progress } from "@/components/progress";
import { Confirm, Sheet, type SheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { shareFile } from "@/platform/files";
import { focusAction } from "@/platform/focus";
import { previousTab, protectUnsaved } from "@/platform/recovery";
import { ApiError, call, temporary } from "@/services/api/client";
import type {
  Correction,
  Language,
  LyricResult,
  Presentation,
  Rename,
  Review,
  Song,
  SongGroup,
  SongSlide,
  StoredSong,
} from "@/services/api/routes";
import {
  type Checkpoint,
  copies,
  currentCopy,
  discardCopy,
  prefix,
  useCheckpoint,
} from "@/services/sync/checkpoints";
import { uid } from "@/services/sync/keys";
import { useDisplay } from "@/theme/display";
import { color, motion } from "@/theme/tokens";
import { assign, usePlan } from "../rundowns/edit";
import { canChangeLink, locked, withItem } from "../rundowns/model";
import { SaveStatus } from "../rundowns/save-status";
import { LanguageOptions } from "./language-picker";
import { LibraryChanges, LyricChanges } from "./lyric-changes";
import { LyricInput, type TextActions, TextToolbar, tooLong } from "./lyric-input";
import {
  applyCorrection,
  type Counts,
  changeSlide,
  changeText,
  columns,
  content,
  gap,
  guess,
  languageNames,
  lyricsText,
  pairLines,
  pairOptions,
  replaceGroup,
  songLanguages,
} from "./lyric-lines";
import { LyricMerge } from "./lyric-merge";
import {
  appendLyric,
  blankLyric,
  dividePairs,
  draftSlides,
  insertSection,
  mergedSlideIds,
  shortParts,
  slideLines,
} from "./lyric-pages";
import { LyricPreview, type PreviewCursor, SlideCanvas } from "./lyric-preview";
import { NewSection } from "./lyric-section";
import { applyLyrics, fullLyrics } from "./lyric-text";
import { PairedSlide } from "./lyric-translation";
import { OrderList, SavedSlides } from "./order";
import { SlideEditor } from "./slide-editor";

type ViewMode = "edit" | "order" | "preview";
type Words = {
  linesPerSlide?: number;
  order?: string[];
  orderCard?: string;
  title: string;
  initialTitle?: string;
  raw: string;
  fullText?: string;
  applied?: Pick<Correction, "before" | "after">[];
  manual?: boolean;
  revision?: string;
  epoch?: string;
  song?: Song;
  selected?: string;
  lastField?: string;
  pairedRows?: Counts;
  additions?: string[];
  deletedSlideIds?: string[];
  beforeText?: Omit<Words, "beforeText"> & { song: Song };
};
type Input = {
  start?: ViewMode;
  songId?: string;
  newFor?: string;
  initialTitle?: string;
  close: () => void;
  added: (item: Presentation, order?: string[], sungLanguage?: Language) => void;
  readOnly?: boolean;
};
type EarlierCopy = Checkpoint<Words>;
function Elapsed({ label }: { label: string }) {
  const [seconds, setSeconds] = useState(0);
  useEffect(() => {
    const start = Date.now();
    const clock = setInterval(() => setSeconds(Math.floor((Date.now() - start) / 1000)), 1000);
    return () => clearInterval(clock);
  }, []);
  return (
    <View style={styles.row}>
      <BusyMark ink={color.brand} />
      <Text accessibilityLiveRegion="polite" variant="label">
        {label}
      </Text>
      {seconds > 1 && (
        <Text muted variant="small" style={{ flexShrink: 0, fontVariant: ["tabular-nums"] }}>
          {seconds} s
        </Text>
      )}
    </View>
  );
}

function ReviewCover({ label, cancel }: { label: string; cancel: () => void }) {
  const t = useT();
  const { reduced } = useDisplay();
  useLayoutEffect(() => {
    focusAction("stop-review", true);
  }, []);
  return (
    <Animated.View
      testID="lyric-review-cover"
      accessibilityViewIsModal
      entering={reduced ? undefined : FadeIn.duration(motion.press)}
      exiting={reduced ? undefined : FadeOut.duration(motion.transition)}
      style={[
        StyleSheet.absoluteFill,
        {
          backgroundColor: "rgba(255,255,255,0.96)",
          alignItems: "center",
          justifyContent: "center",
          padding: 20,
          gap: 14,
        },
      ]}
    >
      <BusyMark ink={color.brand} size={60} />
      <Text
        variant="subheading"
        style={{ textAlign: "center", maxWidth: 360 }}
        accessibilityLiveRegion="polite"
      >
        {label}
      </Text>
      <Button label={t("Cancel review")} tone="secondary" testID="stop-review" onPress={cancel} />
    </Animated.View>
  );
}

function Suggestion({
  entry,
  active,
  song,
  choose,
}: {
  entry: Correction | Rename;
  active: boolean;
  song?: Song;
  choose: (apply: boolean) => void;
}) {
  const t = useT();
  const chorus = "groupId" in entry && entry.after === "Chorus";
  // The booth checks the library arrangement, independent of this card's order.
  const count = chorus
    ? song?.arrangements
        ?.find((a) => a.id === song.selectedArrangement)
        ?.groups.filter((id) => id === entry.groupId).length
    : undefined;
  return (
    <View style={[styles.tight, chorus && { padding: 10 }]}>
      {chorus ? (
        <>
          <Text variant="label">
            {count && count > 1
              ? t("These lyrics appear {{count}} times in the song. Is this the chorus?", { count })
              : t("These lyrics repeat in the song. Is this the chorus?")}
          </Text>
          <Text variant="small" muted>
            {t("Only the heading changes. The lyrics and song order stay the same.")}
          </Text>
        </>
      ) : (
        <LyricChanges rows={[entry]} />
      )}
      <View style={styles.wrap}>
        <Button
          label={t(chorus ? "Mark as Chorus" : "Apply")}
          testID={active ? "apply-lyric" : undefined}
          small
          onPress={() => choose(true)}
        />
        <Button
          label={t(chorus ? "Keep heading" : "Keep")}
          small
          tone="quiet"
          onPress={() => choose(false)}
        />
      </View>
    </View>
  );
}

export function CardLyrics({ start = "edit" }: { start?: ViewMode }) {
  const { active, doc, edit, show, data } = usePlan();
  if (!active) return null;
  return (
    <Lyrics
      start={start}
      songId={active.presentation?.presentationId}
      readOnly={locked(active) || (!active.presentation && !canChangeLink(active))}
      newFor={active.id}
      close={() => show("")}
      added={(song, order, language) => {
        const next = withItem(doc, active.id, (item) =>
          assign(
            item,
            data.presentations,
            song,
            order,
            (data.planProtocol ?? 0) >= 42 && data.planCategories
              ? language || item.sungLanguage || guess(song.name, data.planProtocol)
              : undefined,
          ),
        );
        edit(next);
        show("");
      }}
    />
  );
}

type SheetMode = "close" | "back" | "saving" | "pending" | "local" | "failed";

// A backup must include sections that this card skips, exactly once.
function allSections(song: Song) {
  return lyricsText(
    song,
    song.groups.map((g) => g.id),
  );
}

function draftText(value: Words) {
  const text = value.fullText ?? (value.song ? allSections(value.song) : value.raw);
  return [value.song?.name || value.title, text].filter(Boolean).join("\n\n");
}

// The saved song is shared, but each card can have its own unfinished order.
// Keep the query cache, resume marker and local edits on the same card key.
function lyricDrafts(scope: string, doc: string, songId?: string, newFor?: string) {
  const type = songId ? `lyrics:${JSON.stringify([songId, doc, newFor])}` : `lyrics:new:${newFor}`;
  async function read() {
    const current = copies<Words>(scope, type);
    if (!songId) return current;
    // Older versions keyed the whole draft by song. Only the original
    // card may resume a saved order. Text-only copies have no card id.
    const [here, older] = await Promise.all([current, copies<Words>(scope, `lyrics:${songId}`)]);
    const card = [doc, newFor].join("/");
    return here.concat(older.filter((c) => !c.value.orderCard || c.value.orderCard === card));
  }
  return { type, read };
}

// Older work from this tab can be reviewed, never silently loaded.
// Editing a song title must not disconnect it from the original card form.
function localDraft(saved: EarlierCopy[], scope: string, type: string, songId?: string) {
  const key = previousTab(prefix(scope, type));
  const oldKey = songId && previousTab(prefix(scope, `lyrics:${songId}`));
  return saved.find((c) => c.sameTab || c.key === key || c.key === oldKey);
}
function matchesTitle(value: Words, title?: string) {
  return !title || (value.initialTitle ?? value.title) === title;
}

export function useLyricDraft(newFor: string, songId?: string, readOnly?: boolean, title?: string) {
  const { data, panel, doc } = usePlan();
  const { type, read } = lyricDrafts(data.draftKey, doc.id, songId, newFor);
  const { data: draft } = useQuery({
    queryKey: ["local-lyrics", data.draftKey, type],
    networkMode: "always",
    enabled: !readOnly && panel !== "lyrics" && panel !== "preview" && panel !== "order",
    // Even a quick edit can change the resume action before the default cache timeout.
    staleTime: 0,
    gcTime: 0,
    queryFn: async () => localDraft(await read(), data.draftKey, type, songId) ?? null,
  });
  const resume = !readOnly && draft && matchesTitle(draft.value, title) ? draft.value : undefined;
  const name = resume ? resume.song?.name || resume.title || resume.raw?.trim().split("\n")[0] : undefined;
  return resume
    ? { name, label: draft?.sameTab ? ("Continue lyric draft" as const) : ("Review lyric draft" as const) }
    : undefined;
}
export function LyricAction({ newFor, title, open }: { newFor: string; title?: string; open: () => void }) {
  const t = useT();
  const draft = useLyricDraft(newFor, undefined, false, title);
  return (
    <DetailAction
      label={t(draft?.label ?? "Add lyrics")}
      icon={draft ? PencilLine : MusicNote}
      hint={draft?.name}
      action={open}
    />
  );
}

export function Lyrics(input: Input) {
  const { songId, newFor, close } = input;
  const { data, booth, reachable, doc } = usePlan();
  const t = useT();
  const scope = data.draftKey;
  const { type, read } = lyricDrafts(scope, doc.id, songId, newFor);
  const query = useQuery({
    queryKey: ["lyrics", scope, type],
    networkMode: songId ? "online" : "always",
    gcTime: 0,
    staleTime: Infinity,
    enabled:
      !songId ||
      (reachable && (data.confirmed || !!data.presentations.find((p) => p.id === songId)?.savedLyrics)),
    queryFn: async ({ signal }) => {
      const [saved, stored] = await Promise.all([
        read(),
        songId ? call("song", { path: { id: booth.id, song: songId }, signal }) : Promise.resolve(undefined),
      ]);
      const available = saved.filter(
        (c) =>
          typeof c.value.raw === "string" &&
          typeof c.value.title === "string" &&
          (!songId || (c.value.song?.id === songId && Array.isArray(c.value.song.groups))),
      );
      const previous: EarlierCopy[] = [];
      for (const c of available) {
        if (
          stored &&
          c.value.fullText === undefined &&
          !c.value.order &&
          c.value.song &&
          content(stored.presentation) === content(c.value.song)
        ) {
          if (c.sameTab) await discardCopy(c);
        } else previous.push(c);
      }
      return { previous, stored };
    },
  });
  const { width, scale } = useLayout();
  const title = t(songId ? "Lyrics in the library" : "Song editor");
  const [toolsButton, setToolsButton] = useState<React.ReactNode>();
  const [heading, setHeading] = useState<React.ReactNode>();
  const [overlay, setOverlay] = useState<React.ReactNode>();
  const [footer, setFooter] = useState<React.ReactNode>();
  const exit = useRef<SheetExit>(null);
  const back = useRef<(() => void) | null>(null);
  const [mode, setMode] = useState<SheetMode>("close");
  const guard = mode === "back" || mode === "pending" || mode === "failed";
  const local = mode === "local" || mode === "pending";
  // A fast response can arrive during the native presentation animation.
  // Keep the same sheet open and replace only its contents.
  return (
    <Sheet
      exitRef={exit}
      title={title}
      heading={query.data && heading}
      action={query.data && toolsButton}
      expanded
      onDismiss={close}
      status={
        query.data && (local || mode === "failed") ? (
          <View style={[styles.row, { gap: 4 }]} testID={`lyric-draft-${mode}`}>
            {mode === "failed" ? (
              <WarningCircle size={14} color={color.danger} />
            ) : mode === "local" ? (
              <CheckCircle size={14} color={color.good} />
            ) : (
              <Clock size={14} color={color.muted} />
            )}
            <Text
              variant="caption"
              tone={mode === "failed" ? color.danger : color.muted}
              style={styles.shrink}
              accessibilityLiveRegion="polite"
            >
              {t(
                mode === "failed"
                  ? "Draft not saved"
                  : mode === "pending"
                    ? "Saving draft…"
                    : width < 350 * scale
                      ? "Draft saved locally"
                      : "Draft saved on this device",
              )}
            </Text>
          </View>
        ) : undefined
      }
      onBack={query.data && guard ? () => back.current?.() : undefined}
      wide
      locked={!!query.data && mode === "saving"}
      overlay={query.data && overlay}
      footer={query.data && footer}
    >
      {query.data ? (
        <LyricEditor
          key={[
            type,
            query.data.stored?.epoch,
            query.data.stored?.revision,
            query.data.stored?.comparison?.proof,
          ].join("/")}
          refresh={() => query.refetch()}
          {...input}
          close={() => exit.current?.(close)}
          added={(...args) => exit.current?.(() => input.added(...args))}
          type={type}
          previous={query.data.previous}
          stored={query.data.stored}
          back={back}
          setMode={setMode}
          setHeading={setHeading}
          setToolsButton={setToolsButton}
          setOverlay={setOverlay}
          setFooter={setFooter}
        />
      ) : songId && input.start && input.start !== "edit" && (!query.isEnabled || query.isError) ? (
        <SavedSlides start={input.start} />
      ) : query.isError ? (
        <Notice tone="fault" action={<Button onPress={() => void query.refetch()} label={t("Try again")} />}>
          {problem(query.error)}
        </Notice>
      ) : !reachable || query.fetchStatus === "idle" ? (
        <Text>{t("Connect the booth to read lyrics.")}</Text>
      ) : (
        <Elapsed label={t("Opening lyrics…")} />
      )}
    </Sheet>
  );
}

function LyricEditor({
  refresh,
  setOverlay,
  back,
  setMode,
  setFooter,
  setHeading,
  setToolsButton,
  type,
  songId,
  newFor,
  start = "edit",
  initialTitle = "",
  readOnly,
  added,
  close,
  previous,
  stored,
}: Input & {
  type: string;
  previous: EarlierCopy[];
  stored?: StoredSong;
  back: React.RefObject<(() => void) | null>;
  setMode: (mode: SheetMode) => void;
  refresh: () => Promise<unknown>;
  setOverlay: (value: React.ReactNode) => void;
  setFooter: (value: React.ReactNode) => void;
  setHeading: (value: React.ReactNode) => void;
  setToolsButton: (value: React.ReactNode) => void;
}) {
  const { data, editable, booth, reachable, reload, live, doc, active, patch } = usePlan();
  const t = useT();
  const issue = stored?.libraryIssue;
  const resolve = !!issue && !!active && !locked(active) && !live && !doc.archived;
  const canEdit = ((editable && !readOnly) || resolve) && issue !== "changed" && stored?.editable !== false;
  const canSave = canEdit && reachable && (data.confirmed || data.libraryQueue);
  const match = (copy: EarlierCopy) =>
    !stored || (copy.value.revision === stored.revision && copy.value.epoch === stored.epoch);
  const [local] = useState(() => {
    const found = canEdit && localDraft(previous, data.draftKey, type, songId);
    return found && matchesTitle(found.value, initialTitle) ? found : undefined;
  });
  const same = local?.sameTab && match(local) ? local : undefined;
  const [resumed, resume] = useState(same);
  const [other, queue] = useState(() =>
    local ? [...(same ? [] : [local]), ...previous.filter((c) => c !== local)] : previous,
  );
  const [earlier, expose] = useState(!!local && !same);
  const [confirm, ask] = useState<"close" | "discard" | "booth" | "slides" | "active">();
  const [discarding, setDiscarding] = useState(false);
  const [discardFailed, setDiscardFailed] = useState(false);
  const [publishing, publish] = useState(false);
  const [compare, comparing] = useState<"local" | "queued">();
  const [blocked, explainStorage] = useState(false);
  const earlierCopy = other[0];
  const [draft, setWords] = useState<Words>(
    () => same?.value ?? { title: initialTitle, initialTitle, raw: "", song: stored?.presentation },
  );
  const [textMode, setTextMode] = useState(false);
  const parsed = useMemo(
    () =>
      draft.fullText !== undefined && draft.song
        ? applyLyrics(draft.song, draft.fullText, draft.additions)
        : undefined,
    [draft.fullText, draft.song, draft.additions],
  );
  const additions = [...(draft.additions ?? []), ...(parsed?.added ?? [])];
  // Open a complete draft in Formatted without writing back to storage.
  // Text can still show the exact input, including the writer's spacing.
  const words: Words =
    !textMode && parsed?.song
      ? { ...draft, song: parsed.song, additions, fullText: undefined, lastField: undefined }
      : draft;
  const [addingSection, showSections] = useState(false);
  const [selected, select] = useState(words.selected);
  const [dirty, mark] = useState(!!same);
  const [menu, showMenu] = useState<"tools" | "manage" | "languages" | { remove: Language }>();
  const removeTranslation = typeof menu === "object" ? menu.remove : undefined;
  const pairing = menu === "languages";
  const optionsExit = useRef<SheetExit>(null);
  const confirmExit = useRef<SheetExit>(null);
  const storageExit = useRef<SheetExit>(null);
  function finishTool(task: () => void) {
    optionsExit.current?.(() => {
      showMenu(undefined);
      task();
    });
  }
  function cancelRemoval() {
    showMenu("manage");
    focusAction(`remove-${removeTranslation}`, true);
  }
  const [view, tab] = useState<ViewMode>(words.song && words.fullText === undefined ? start : "edit");
  const [editTitle, titleEdit] = useState(false);
  const [arranging, arrange] = useState(false);
  const [showReport, report] = useState(false);
  const [rename, naming] = useState(false);
  const [initialReview, reviewingInitial] = useState(!!words.applied?.length);
  const [slideId, locate] = useState<string>();
  const [focused, focusSlide] = useState<string>();
  const lastField = useRef(words.lastField);
  const [nextField, focusNext] = useState(start === "edit" ? words.lastField : undefined);
  const { scale, width } = useLayout();
  const inlinePreview = Math.min(880, width - 48) >= 790 * scale;
  const cursor = useRef<PreviewCursor | undefined>(undefined);

  const commit = useRef<() => void>(null);
  const check = useRef<() => void>(null);
  useImperativeHandle(check, () => () => void refine());
  const [fault, fail] = useState("");
  const [status, notify] = useState("");
  const [copied, copiedText] = useState("");
  const [proposal, propose] = useState<LyricResult>();
  const [edits, setEdits] = useState<Correction[]>([]);
  const [renames, setNames] = useState<Rename[]>([]);
  const [reference, describeReview] = useState("");
  const [outcome, summary] = useState(() =>
    words.applied?.length ? t("Automatic corrections · {{count}}", { count: words.applied.length }) : "",
  );
  const [reviewing, phase] = useState("");
  const [saving, wait] = useState("");
  const [inputs] = useState(() => new Map<string, React.ComponentRef<typeof TextInput>>());
  const review = useRef<AbortController | undefined>(undefined);
  const savingSong = useRef<AbortController | undefined>(undefined);
  const paste = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const textTools = useRef<TextActions>(null);
  const rawInput = useRef<React.ComponentRef<typeof TextInput>>(null);
  const checkpoint = useCheckpoint<Words>(data.draftKey, type, resumed);

  const cardKey = stored ? [doc.id, active?.id].join("/") : type;
  const cardLink =
    stored && active && active.presentation?.presentationId === songId ? active.presentation : undefined;
  const order = words.orderCard === cardKey ? words.order : undefined;
  const song = parsed?.song ?? words.song;
  const groups = song?.groups ?? [];
  const current = groups.find((g) => g.id === selected) ?? groups[0];
  const shorter = useMemo(() => shortParts(groups), [groups]);
  const link = { name: song?.name ?? "", ...cardLink, groupOrder: order ?? cardLink?.groupOrder };
  // A clean, linked song only changes the card. Once words or slides are
  // in a draft, their order must stay with those edits until publication.
  const cardOrder = !dirty && !issue && !!cardLink && editable && !readOnly;
  const counts = words.pairedRows ?? {};
  const translation = song && pairOptions(song, counts, data.planProtocol);
  const savedLanguages = stored && pairOptions(stored.presentation, {}).used;
  const paired = !!translation?.pair;
  const removable = translation?.pair?.translations.filter((col) => !savedLanguages?.has(col.language)) ?? [];
  const isAdded = (page: SongSlide) => additions.includes(page.id);
  const empty = groups.find((g) =>
    g.slides.some((p) => isAdded(p) && !p.lyricLanguages && !p.elements.some((e) => e.text?.text.trim())),
  );
  const unnamed = groups.find((g) => additions.includes(g.id) && !g.name.trim());
  const full = textMode || words.fullText !== undefined;
  const source = draft.fullText ?? (song && !paired && !empty && !unnamed ? fullLyrics(song) : undefined);
  const deletedIds = useMemo(() => {
    if (!stored || !song || !words.deletedSlideIds?.length) return [];
    const requested = new Set(words.deletedSlideIds);
    return mergedSlideIds(stored.presentation, song).filter((id) => requested.has(id));
  }, [stored, song, words.deletedSlideIds]);
  const mergedIds = useMemo(
    () => (stored && song ? mergedSlideIds(stored.presentation, song, deletedIds) : []),
    [stored, song, deletedIds],
  );
  const deleteUpgrade = deletedIds.length > 0 && !data.features.includes("lyricDelete");
  const mergeUpgrade = mergedIds.length > 0 && !data.features.includes("lyricMerge");
  const needsUpgrade =
    deleteUpgrade ||
    mergeUpgrade ||
    (!!stored && additions.length > 0 && !data.features.includes("lyricStructure"));
  const canPair = !empty && canEdit && (data.planProtocol ?? 0) >= 41 && translation?.supported;
  const incomplete = translation?.incomplete;
  const flagged = (g: SongGroup, corrections = edits, labels = renames) =>
    labels.some((r) => r.groupId === g.id) ||
    g.slides.some((s) => corrections.some((c) => c.slideId === s.id));
  const marked = groups.filter((g) => flagged(g));
  const title = song?.name ?? words.title;
  const available = canEdit && !saving && !discarding;
  const canType = available && !reviewing;
  const canReview = available && reachable && !paired;
  const id = booth.id;
  const layout = song ? draftSlides(song, counts) : undefined;
  const inEditor = view === "edit";
  function chooseSection(id: string, target?: string) {
    if (id !== selected) lastField.current = undefined;
    if (!target || target !== cursor.current?.id) cursor.current = undefined;
    select(id);
    locate(target);
    naming(false);
    showMenu(undefined);
  }
  useLayoutEffect(() => {
    if (nextField) {
      const field = inputs.get(nextField);
      if (field) field.focus();
      else focusAction(nextField, true);
      focusNext(undefined);
    }
  }, [nextField, inputs]);
  function goToGap() {
    if (!incomplete) return;
    tab("edit");
    chooseSection(incomplete.id);
    const firstGap = incomplete.slides.find((s) =>
      columns(s, counts).some((c) => c.rows.some((row) => !row.trim())),
    );
    if (firstGap) {
      const col = columns(firstGap, counts).find((c) => c.rows.some((row) => !row.trim()));
      if (col)
        focusNext(["pair", firstGap.id, col.language, col.rows.findIndex((row) => !row.trim())].join("-"));
    }
  }

  useEffect(
    () => () => {
      clearTimeout(paste.current);
      review.current?.abort();
      savingSong.current?.abort();
    },
    [],
  );
  useEffect(() => {
    if (!canReview) {
      review.current?.abort();
      phase("");
      clearTimeout(paste.current);
    }
    if (!reachable || live) savingSong.current?.abort();
  }, [canReview, reachable, live]);
  useEffect(() => {
    if (saving) return protectUnsaved();
  }, [saving]);

  function persist(next: Words, group = selected) {
    if (!canType) return;
    mark(true);
    setWords(next);
    notify("");
    fail("");
    copiedText("");
    describeReview("");
    summary("");
    reviewingInitial(false);
    report(false);
    // Keep only applied text pairs with the draft. Do not persist a signing
    // credential, pending suggestions or a reference service response.
    saveDraft({ ...next, lastField: lastField.current }, group);
  }
  function saveDraft(next: Words, group = selected) {
    checkpoint.save(
      stored
        ? { ...next, selected: group, revision: stored.revision, epoch: stored.epoch }
        : { ...next, selected: group },
    );
  }
  function reset() {
    clearTimeout(paste.current);
    review.current?.abort();
    review.current = undefined;
    phase("");
    setEdits([]);
    setNames([]);
    propose(undefined);
    describeReview("");
    showMenu(undefined);
  }
  function stop() {
    clearTimeout(paste.current);
    review.current?.abort();
    review.current = undefined;
    phase("");
    notify(t("Review canceled. Your lyrics did not change."));
    focusAction("refine");
  }
  // Back cancels the current step before the platform starts closing the sheet.
  const mode =
    saving || discarding
      ? "saving"
      : reviewing
        ? "back"
        : !dirty
          ? "close"
          : checkpoint.pending
            ? "pending"
            : checkpoint.failed
              ? "failed"
              : "local";
  useLayoutEffect(() => setMode(mode), [mode, setMode]);
  useImperativeHandle(back, () => requestBack);
  const focusTitle = !!songId || !!same?.value.song || width < 310 * scale;
  useEffect(() => {
    focusAction(local && !same ? "earlier-copy" : focusTitle ? "song-title" : "raw-lyrics");
  }, [focusTitle, local, same]);
  function requestBack() {
    if (saving) return;
    if (reviewing) {
      stop();
      return;
    }
    if (dirty && checkpoint.failed && !checkpoint.pending) {
      explainStorage(true);
      return;
    }
    if (dirty && checkpoint.pending)
      void checkpoint.flush().then((ok) => {
        if (ok) close();
      });
  }
  function changeGroup(updated: SongGroup) {
    if (song) persist({ ...words, song: replaceGroup(song, updated) }, updated.id);
  }
  function textIssue() {
    if (!parsed?.error) return false;
    fail(t(parsed.error, { section: parsed.section ?? "" }));
    focusAction("raw-lyrics", true);
    return true;
  }
  function finishText(target: ViewMode) {
    if (!canType || !song || textIssue()) return;
    Keyboard.dismiss();
    if (parsed?.song) {
      const first = groups.find((g) => g.slides.some((s) => parsed.added.includes(s.id)));
      const group = first ?? current;
      const page = group.slides.find((s) => parsed.added.includes(s.id));
      chooseSection(group.id, page?.id);
      lastField.current = undefined;
      persist(
        {
          ...words,
          song,
          fullText: undefined,
          additions,
        },
        group.id,
      );
    }
    setTextMode(false);
    tab(target);
    if (target === "edit") focusAction("selected-section", true);
  }
  function focusLyrics(group: SongGroup, page: SongSlide) {
    tab("edit");
    chooseSection(group.id, page.id);
    const field = page.lyricLanguages
      ? ["pair", page.id, page.lyricLanguages.source, 0].join("-")
      : ["lyric-slide", page.id].join("-");
    lastField.current = field;
    focusNext(field);
  }
  function appendPage(name?: string, within = current) {
    showSections(false);
    if (!song || !current || !canType) return;
    const page = blankLyric(translation?.pair);
    const group = name ? { id: uid(), name, slides: [page] } : appendLyric(within, page);
    const next = name ? insertSection(song, groups.length, group) : replaceGroup(song, group);
    focusLyrics(group, page);
    persist(
      { ...words, song: next, additions: [...additions, ...(name ? [group.id] : []), page.id] },
      group.id,
    );
  }
  function applySlides(updated: SongGroup, deletedSlideIds: string[]) {
    if (!canType || !song || current.id !== updated.id) return;
    const drop = !updated.slides.length;
    if (drop && (!additions.includes(current.id) || groups.length < 2)) return;
    const keep = (id: string) => id !== current.id;
    const next = drop
      ? {
          ...song,
          groups: groups.filter((g) => keep(g.id)),
          arrangements: song.arrangements?.map((a) => ({ ...a, groups: a.groups.filter(keep) })),
        }
      : replaceGroup(song, updated);
    const nextId = drop ? next.groups[Math.max(0, groups.indexOf(current) - 1)].id : current.id;
    const before = new Set(current.slides.map((s) => s.id));
    const saved = stored?.presentation.groups.find((g) => g.id === current.id);
    const added = updated.slides.filter((s) =>
      stored ? !saved?.slides.some((p) => p.id === s.id) : isAdded(s),
    );
    const pairedRows = { ...counts };
    for (const slide of current.slides) delete pairedRows[slide.id];
    for (const slide of updated.slides)
      if (slide.lyricLanguages)
        pairedRows[slide.id] =
          gap(current, counts) && counts[slide.id] ? counts[slide.id] : slideLines(slide).length;
    lastField.current = undefined;
    setEdits(edits.filter((e) => !before.has(e.slideId)));
    if (drop) setNames(renames.filter((r) => keep(r.groupId)));
    chooseSection(nextId);
    const custom = drop && order ? order.filter(keep) : order;
    persist(
      {
        ...words,
        song: next,
        pairedRows,
        deletedSlideIds,
        ...(drop && order
          ? { order: JSON.stringify(custom) === JSON.stringify(cardLink?.groupOrder) ? undefined : custom }
          : {}),
        additions: [
          ...additions.filter((id) => !before.has(id) && (!drop || keep(id))),
          ...added.map((s) => s.id),
        ],
      },
      nextId,
    );
    arrange(false);
    locate(undefined);
    focusAction("arrange", true);
  }
  async function copy(value: string) {
    try {
      if (!(await Clipboard.setStringAsync(value))) throw Error();
      copiedText(t("Lyrics copied"));
    } catch {
      try {
        await shareFile(value, "lyrics.txt", "text/plain");
        copiedText(t("Lyrics exported"));
      } catch {
        fail(t("Select the lyrics and copy them manually."));
      }
    }
  }
  async function restore(copy: EarlierCopy) {
    const value = await currentCopy(copy).catch(() => undefined);
    if (!value) {
      fail(t("This form changed in another tab. Reopen the rundown."));
      return;
    }
    reset();
    resume(copy);
    setTextMode(false);
    setWords(value);
    mark(true);
    saveDraft(value, value.selected);
    select(value.selected);
    lastField.current = value.fullText === undefined ? value.lastField : undefined;
    focusNext(lastField.current);
    queue(other.slice(1));
    expose(false);
    tab("edit");
    if (!lastField.current) focusAction(value.song ? "song-title" : "raw-lyrics", true);
  }

  function display(result: Review, from: Song, prepared?: LyricResult) {
    const names = result.sectionRenames ?? [];
    const suggestions = result.suggestions ?? [];
    setEdits(suggestions);
    setNames(names);
    const next = from.groups.find((g) => flagged(g, suggestions, names));
    // Both protobuf enum numbers and their JSON names are valid in the PIC contract.
    const matched = result.status === 1 || result.status === "LYRIC_REFERENCE_STATUS_MATCHED";
    const checked = matched || result.status === 2 || result.status === "LYRIC_REFERENCE_STATUS_NO_MATCH";
    const automatic = prepared?.corrections?.filter((c) => c.auto).length ?? 0;
    describeReview(
      checked
        ? matched
          ? t("Reference matched. Spelling checked.")
          : t("No matching reference. Spelling checked.")
        : "",
    );
    const findings = suggestions.length + names.length;
    summary(
      findings
        ? ""
        : automatic
          ? t("Automatic corrections · {{count}}", { count: automatic })
          : prepared
            ? t("Slides prepared · {{count}}", {
                count: from.groups.reduce((n, g) => n + g.slides.length, 0),
              })
            : t("No changes suggested"),
    );
    reviewingInitial(!!prepared);
    report(!prepared);
    if (next) {
      if (!current || !flagged(current, suggestions, names)) chooseSection(next.id);
      focusAction("next-finding");
    } else focusAction("review-outcome", false, prepared ? "lyric-tabs" : undefined);
  }
  async function refine(source = words) {
    if (!canReview || savingSong.current || review.current) return;
    const draft = source.song;
    if (!draft && (!source.raw.trim() || tooLong(source.raw))) return;
    Keyboard.dismiss();
    showMenu(undefined);
    report(false);
    summary("");
    reviewingInitial(false);
    clearTimeout(paste.current);
    const controller = new AbortController();
    review.current = controller;
    const { signal } = controller;
    phase(t("Checking spelling, references and repeated lyrics"));
    setEdits([]);
    setNames([]);
    fail("");
    notify("");
    describeReview("");
    copiedText("");

    try {
      const result = await call("reviewLyrics", {
        path: { id },
        signal,
        timeout: 48000,
        body: draft
          ? { draft, wording: true, songMap: true }
          : {
              title: source.title.trim(),
              text: source.raw,
              linesPerSlide: source.linesPerSlide,
              reviewOnly: !!source.manual,
            },
      });
      if (signal.aborted) return;
      if (draft) display(result, draft);
      else {
        propose(result);
        if (result.presentation && !result.fromLibrary) {
          const next = {
            ...source,
            song: result.presentation,
            beforeText: undefined,
            applied: result.corrections
              ?.filter((c) => c.auto)
              .map(({ before, after }) => ({ before, after })),
            order: result.itemGroupOrder,
            orderCard: cardKey,
          };
          persist(next, result.presentation.groups[0]?.id);
          chooseSection(result.presentation.groups[0]?.id);
          tab("edit");
          display(result.review ?? {}, result.presentation, result);
          if (!result.presentation.name.trim()) focusAction("song-title");
        } else focusAction("refine");
      }
    } catch (e) {
      if (!signal.aborted) {
        fail(
          e instanceof Error && e.name === "TimeoutError"
            ? t("Review timed out. Select Check lyrics to try again.")
            : problem(e),
        );
        focusAction("refine");
      }
    } finally {
      if (review.current === controller) {
        review.current = undefined;
        phase("");
      }
    }
  }
  function textEdit(next: Words, auto = false) {
    if (!canType || review.current) return;
    reset();
    persist(next);
    if (auto && canReview && !next.manual) paste.current = setTimeout(() => void refine(next), 450);
  }
  function decide(section: SongGroup, entry: Correction | Rename, use: boolean) {
    if (!canType || reviewing) return;
    if (section !== current) chooseSection(section.id);
    let suggestions = edits,
      labels = renames;
    if ("groupId" in entry) {
      if (use && section.name === entry.before) changeGroup({ ...section, name: entry.after });
      labels = renames.filter((r) => r !== entry);
      setNames(labels);
    } else {
      const result = use ? applyCorrection(section, edits, entry) : undefined;
      if (result) changeGroup(result.group);
      else if (use) fail(t("Lyrics changed. Select Check lyrics again."));
      suggestions = result?.entries ?? edits.filter((c) => c !== entry);
      setEdits(suggestions);
    }
    if (!suggestions.length && !labels.length) {
      reviewingInitial(false);
      summary(t("Review complete"));
    }
    focusAction(
      flagged(section, suggestions, labels)
        ? "apply-lyric"
        : groups.some((g) => flagged(g, suggestions, labels))
          ? "next-finding"
          : "selected-section",
    );
  }
  async function chooseExisting(item: Presentation, order?: string[]) {
    if (!canType) return;
    // A title match alone is not proof that the pasted lyrics are in the library.
    if (proposal?.fromLibrary) await checkpoint.clear();
    else if (!(await checkpoint.flush())) {
      explainStorage(true);
      return;
    }
    added(
      item,
      order,
      (newFor === active?.id && active?.sungLanguage) || guess(words.raw || item.name, data.planProtocol),
    );
  }
  async function save(useBooth = false, merged?: Song) {
    if (!song || reviewing || savingSong.current || parsed?.error) return;
    if (
      useBooth || merged
        ? !resolve || !reachable
        : !canSave || !song.name.trim() || incomplete || empty || unnamed || needsUpgrade || pairing
    )
      return;
    const request = new AbortController();
    savingSong.current = request;
    wait(t("Saving lyrics…"));
    fail("");
    notify("");
    copiedText("");
    const options = { signal: request.signal, timeout: 36000 };
    let key = song.id;
    try {
      if (stored && order && !issue && content(song) === content(stored.presentation)) {
        // Card order does not change the shared song or its revision.
      } else if (stored) {
        await call("saveSong", {
          ...options,
          path: { id, song: song.id },
          body: {
            presentation: merged ?? song,
            mergedSlideIds: !useBooth && !merged && mergedIds.length ? mergedIds : undefined,
            deletedSlideIds: !useBooth && !merged && deletedIds.length ? deletedIds : undefined,
            mergeSource: merged ? stored.comparison?.proof : undefined,
            baseRevision: stored.revision,
            epoch: stored.epoch,
            source: stored.source,
            useBooth,
          },
        });
      } else {
        // Preparation credentials are never persisted with a local draft.
        let preparation = proposal?.preparation;
        if (!preparation || Number(preparation.split(".")[0]) * 1000 < Date.now()) {
          const fresh = await call("reviewLyrics", {
            ...options,
            path: { id },
            body: {
              title: song.name,
              text: words.raw || lyricsText(song),
              linesPerSlide: words.linesPerSlide,
              reviewOnly: true,
            },
          });
          if (!fresh.preparation || !fresh.presentation || fresh.fromLibrary) {
            fail(t("A song with this title already exists. Select it or enter a different title."));
            return;
          }
          preparation = fresh.preparation;
          key = fresh.presentation.id;
        }
        const done = await call("createSong", {
          ...options,
          path: { id },
          body: { presentation: { ...song, id: key }, preparation },
        });
        key = done.id;
      }
    } catch (error) {
      if (
        stored &&
        error instanceof ApiError &&
        error.status === 409 &&
        !request.signal.aborted &&
        (await checkpoint.flush())
      ) {
        // A refresh can remount the editor. Commit the local draft first so
        // that a late operator save always opens the comparison with it intact.
        await refresh();
      }
      let confirmed = false;
      if (!useBooth && temporary(error) && !request.signal.aborted) {
        wait(t("Checking the saved copy…"));
        try {
          const latest = await call("song", {
            path: { id, song: key },
            signal: request.signal,
            timeout: 13000,
          });
          confirmed =
            latest.presentation.id === key &&
            !latest.libraryIssue &&
            content(latest.presentation) === content(merged ?? song);
        } catch {
          /* Leave the local changes available for a retry. */
        }
      }
      if (!confirmed) {
        fail(
          temporary(error)
            ? t("Save unconfirmed. Check the connection and retry with this draft.")
            : problem(error),
        );
        return;
      }
    } finally {
      savingSong.current = undefined;
      wait("");
    }
    if (request.signal.aborted) return;
    await checkpoint.clear();
    void reload();
    if (stored) {
      if (cardLink && !useBooth) {
        const language =
          !active?.sungLanguage &&
          data.planCategories &&
          (data.planProtocol ?? 0) >= 42 &&
          (translation?.pair?.primary ?? translation?.original);
        if (order || language)
          patch({
            ...(order ? { presentation: { ...cardLink, groupOrder: order } } : {}),
            ...(language ? { sungLanguage: language, libraryCategory: "Song" as const } : {}),
          });
      }
      close();
    } else
      added(
        { id: key, name: song.name, library: "Song" },
        order,
        (newFor === active?.id && active?.sungLanguage) ||
          translation?.pair?.primary ||
          translation?.original,
      );
  }
  const removingLines = removeTranslation
    ? groups.flatMap((g) =>
        g.slides.flatMap(
          (slide) =>
            columns(slide, counts)
              .find((c) => c.language === removeTranslation)
              ?.rows.filter((line) => line.trim()) ?? [],
        ),
      )
    : [];
  const priorSlides = words.beforeText;
  function restoreSlides() {
    if (!priorSlides) return;
    reset();
    ask(undefined);
    const id = priorSlides.selected ?? priorSlides.song.groups[0]?.id;
    persist(priorSlides, id);
    if (id) chooseSection(id);
    focusAction("song-title", true);
  }
  async function discardActive() {
    if (discarding || !dirty || saving || reviewing) return;
    setDiscarding(true);
    setDiscardFailed(false);
    try {
      if (await checkpoint.discard()) {
        confirmExit.current?.(() => {
          ask(undefined);
          close();
        });
        return;
      }
    } catch {
      // The editable copy stays open until deletion is confirmed.
    }
    setDiscarding(false);
    setDiscardFailed(true);
  }
  const discardLabel = t(stored ? "Discard changes" : "Discard draft");
  const confirmation = confirm && (
    <Confirm
      exitRef={confirmExit}
      busy={discarding}
      title={t(
        confirm === "active"
          ? stored
            ? "Discard changes to this song?"
            : "Discard this draft?"
          : confirm === "slides"
            ? "Discard full text edits?"
            : confirm === "booth"
              ? "Use the booth lyrics?"
              : confirm === "close"
                ? "Discard unsaved lyrics?"
                : "Discard earlier draft?",
      )}
      action={confirm === "active" ? discardLabel : t("Discard")}
      onCancel={() => {
        if (confirm === "active") focusAction("lyric-tools", true);
        ask(undefined);
      }}
      onConfirm={() => {
        if (confirm === "active") return void discardActive();
        confirmExit.current?.(() => {
          ask(undefined);
          if (confirm === "slides") return restoreSlides();
          if (confirm === "booth") {
            ask(undefined);
            void save(true);
            return;
          }
          if (confirm === "close") {
            close();
            return;
          }
          void discardCopy(earlierCopy);
          queue(other.slice(1));
          expose(false);
        });
      }}
    >
      {confirm === "active"
        ? [
            stored?.presentation.name || title.trim() || words.raw.split("\n")[0]?.trim().slice(0, 80),
            t(
              stored
                ? "Only your unsaved changes will be discarded. The library song and saved order will stay the same."
                : "This deletes the entire draft, including lyrics, translations and song order. You cannot undo this action.",
            ),
            discardFailed && t("Could not discard this draft. Try again."),
          ]
            .filter(Boolean)
            .join("\n")
        : t(
            confirm === "slides"
              ? "The previous slides and song order will return. Changes to the full text will be lost."
              : confirm === "booth"
                ? "This removes the pending lyrics from myPlan."
                : confirm === "discard" && stored
                  ? "Only your unsaved changes will be discarded. The library song and saved order will stay the same."
                  : "You cannot undo this action.",
          )}
    </Confirm>
  );

  const progress = saving || reviewing;
  const showTitle = !song || editTitle || !title.trim();
  const canRename = canType && inEditor;
  const compactHeading = !!song;
  useLayoutEffect(() => {
    if (!compactHeading) {
      setHeading(undefined);
      return;
    }
    const heading = (
      <Text
        variant="subheading"
        numberOfLines={width < 310 * scale ? 1 : 2}
        style={styles.shrink}
        accessibilityRole="header"
      >
        {showTitle ? t("Song editor") : title.trim()}
      </Text>
    );
    setHeading(
      canRename && !showTitle ? (
        <Row
          testID="song-title"
          label={t("Edit song title")}
          style={{ paddingHorizontal: 0, alignSelf: "flex-start", maxWidth: "100%" }}
          onPress={() => {
            titleEdit(true);
            focusNext("title-input");
          }}
        >
          {heading}
          <View>
            <PencilSimple size={16} color={color.muted} />
          </View>
        </Row>
      ) : (
        <View style={{ minHeight: 44, justifyContent: "center" }}>{heading}</View>
      ),
    );
  }, [canRename, compactHeading, showTitle, title, t, setHeading, width, scale]);
  const corrections = words.applied ?? [];
  const missing = proposal?.sectionIssue;
  const initial = proposal?.presentation;
  const library = proposal?.fromLibrary && initial;
  const plain = words.fullText ?? (song ? `${song.name}\n\n${allSections(song)}` : words.raw);
  const sharedChange = !!stored && !!song && content(song) !== content(stored.presentation);
  const needsTitle = !!song && !title.trim();
  const ready =
    canSave &&
    !progress &&
    !incomplete &&
    !empty &&
    !unnamed &&
    !needsUpgrade &&
    !needsTitle &&
    groups.length > 0 &&
    (!stored || sharedChange || !!order || !!issue);
  const primaryLabel =
    !canEdit ||
    library ||
    (stored && !inEditor && !dirty && !issue) ||
    (!song && (missing || proposal?.existingSongs?.length))
      ? undefined
      : reviewing
        ? t("Cancel review")
        : !song
          ? t(priorSlides ? "Rebuild slides" : "Process lyrics")
          : needsTitle
            ? t("Enter song title")
            : unnamed
              ? t("Add lyric heading")
              : empty
                ? t("Fill empty slide")
                : incomplete
                  ? t("Go to missing line")
                  : stored
                    ? order && !sharedChange
                      ? t("Save order")
                      : t("Save lyrics")
                    : t("Save and use song");
  const disabled =
    !!saving ||
    (!reviewing &&
      !parsed?.error &&
      (!song
        ? !canReview || !words.raw.trim() || tooLong(words.raw)
        : !needsTitle && !unnamed && !empty && !incomplete && !ready));
  useImperativeHandle(commit, () => () => {
    if (disabled) return;
    if (reviewing) stop();
    else if (full && textIssue()) return;
    else if (!song) void refine();
    else if (needsTitle) {
      tab("edit");
      titleEdit(true);
      focusNext("title-input");
    } else if (unnamed) {
      tab("edit");
      chooseSection(unnamed.id);
      naming(true);
      focusNext("section-name");
    } else if (empty) {
      const page = empty.slides.find(
        (p) => isAdded(p) && !p.lyricLanguages && !p.elements.some((e) => e.text?.text.trim()),
      );
      if (page) focusLyrics(empty, page);
    } else if (incomplete) goToGap();
    else if (sharedChange) {
      Keyboard.dismiss();
      publish(true);
    } else void save();
  });
  useLayoutEffect(() => {
    setOverlay(reviewing ? <ReviewCover label={reviewing} cancel={() => commit.current?.()} /> : null);
  }, [reviewing, setOverlay]);
  const buttonId = !song ? "refine" : "save-lyrics";
  const tools = !!song && inEditor && canEdit && !full;
  const folded = paired || width < 358 * scale;
  const hasOptions =
    tools && (!paired || canPair || removable.length > 0 || (!initialReview && corrections.length > 0));
  const showTools = canEdit && (hasOptions || dirty);
  const toolsDisabled = !!progress || discarding;
  useLayoutEffect(() => {
    setToolsButton(
      showTools ? (
        <Button
          label={t("Lyric tools")}
          testID="lyric-tools"
          icon={DotsThree}
          onlyIcon
          tone="quiet"
          disabled={toolsDisabled}
          onPress={() => {
            clearTimeout(paste.current);
            Keyboard.dismiss();
            showMenu("tools");
          }}
        />
      ) : null,
    );
  }, [showTools, toolsDisabled, setToolsButton, t]);
  useLayoutEffect(() => {
    setFooter(
      primaryLabel && !reviewing ? (
        <View style={{ gap: 6 }}>
          {saving ? (
            <View style={[styles.row, { minHeight: 48, justifyContent: "center" }]}>
              <Elapsed label={saving} />
            </View>
          ) : (
            <View style={{ gap: 6 }}>
              {full && <TextToolbar actions={textTools} disabled={!canType} />}
              {tools && !folded && (
                <View style={[styles.wrap, { justifyContent: "space-between", gap: 2 }]}>
                  {canPair && (
                    <Button
                      label={t("Add translation")}
                      testID="add-translation"
                      icon={Globe}
                      small
                      tone="quiet"
                      onPress={() => {
                        Keyboard.dismiss();
                        showMenu("languages");
                      }}
                    />
                  )}
                  <Button
                    label={t("Check lyrics")}
                    testID="refine"
                    icon={CheckCircle}
                    disabled={!canReview}
                    small
                    tone="quiet"
                    onPress={() => check.current?.()}
                  />
                </View>
              )}
              {needsUpgrade ? (
                <View style={[styles.row, { minHeight: 44, paddingHorizontal: 8 }]}>
                  <WarningCircle size={19} color={color.wait} />
                  <Text style={styles.shrink} variant="small">
                    {t(
                      deleteUpgrade
                        ? "Update myPresenter at the booth to remove saved slides."
                        : mergeUpgrade
                          ? "Update myPresenter at the booth to save merged slides."
                          : "Update myPresenter at the booth to save new sections and slides.",
                    )}
                  </Text>
                </View>
              ) : (
                <Button
                  testID={buttonId}
                  label={primaryLabel}
                  disabled={disabled}
                  tone="primary"
                  onPress={() => commit.current?.()}
                />
              )}
            </View>
          )}
        </View>
      ) : null,
    );
  }, [
    primaryLabel,
    needsUpgrade,
    mergeUpgrade,
    deleteUpgrade,
    buttonId,
    disabled,
    saving,
    reviewing,
    setFooter,
    tools,
    canPair,
    folded,
    canReview,
    t,
    full,
    canType,
  ]);
  return (
    <>
      {issue === "changed" && stored?.comparison && resolve ? (
        <Notice
          tone="wait"
          action={
            <Button
              label={t("Compare lyrics")}
              onPress={() => comparing("queued")}
              disabled={!!saving || !reachable}
            />
          }
        >
          {t("The operator also edited this song.")}
        </Notice>
      ) : (
        issue && (
          <Notice tone="wait">
            {t(
              issue === "changed"
                ? "The booth lyrics changed. Copy your draft before using the booth lyrics."
                : issue === "title"
                  ? "A song with this title already exists. Select it or enter a different title."
                  : issue === "missing"
                    ? "The song was removed at the booth. Save to add it again."
                    : "Check the song and save again to retry the transfer.",
            )}
          </Notice>
        )
      )}
      {earlierCopy && (
        <View style={styles.tight}>
          <Button
            label={t(match(earlierCopy) ? "Draft on this device" : "Earlier draft · Library updated")}
            testID="earlier-copy"
            accessibilityState={{ expanded: earlier }}
            end={CaretDown}
            onPress={() => expose(!earlier)}
          />
          {earlier && (
            <>
              {!match(earlierCopy) && <Text muted>{t("The operator also edited this song.")}</Text>}
              <View style={styles.wrap}>
                {!match(earlierCopy) && stored && earlierCopy.value.song && canType && !dirty && (
                  <Button
                    testID="compare-lyrics"
                    label={t("Compare lyrics")}
                    onPress={() => comparing("local")}
                  />
                )}
                {match(earlierCopy) && canType && !dirty && (
                  <Button label={t("Resume draft")} onPress={() => void restore(earlierCopy)} />
                )}
                <Button label={t("Copy draft")} onPress={() => void copy(draftText(earlierCopy.value))} />
                <Button label={t("Discard earlier draft")} tone="quiet" onPress={() => ask("discard")} />
              </View>
              <Text selectable numberOfLines={4} variant="small" muted>
                {draftText(earlierCopy.value)}
              </Text>
            </>
          )}
        </View>
      )}
      {checkpoint.failed && (
        <Notice
          tone="fault"
          action={
            <View style={styles.wrap}>
              <Button label={t("Try again")} disabled={checkpoint.pending} onPress={() => saveDraft(words)} />
              <Button label={t("Copy draft")} icon={Copy} onPress={() => void copy(draftText(words))} />
            </View>
          }
        >
          {t("Keep the editor open. Your latest changes could not be saved on this device.")}
        </Notice>
      )}
      {blocked && (
        <Sheet exitRef={storageExit} title={t("Draft not saved")} onDismiss={() => explainStorage(false)}>
          <Text>{t("Try again or copy the draft before closing.")}</Text>
          <Button
            label={t("Try again")}
            tone="primary"
            onPress={() =>
              storageExit.current?.(() => {
                explainStorage(false);
                saveDraft(words);
              })
            }
          />
          <Button label={t("Copy draft")} icon={Copy} onPress={() => void copy(draftText(words))} />
          {!!copied && <Text accessibilityLiveRegion="polite">{copied}</Text>}
          {!!fault && <Text tone={color.danger}>{fault}</Text>}
          <Button
            label={t("Discard unsaved lyrics")}
            tone="quiet"
            onPress={() =>
              storageExit.current?.(() => {
                explainStorage(false);
                ask("close");
              })
            }
          />
        </Sheet>
      )}
      {stored?.editable === false && (
        <Notice>{t("Use myPresenter to edit songs with custom layers.")}</Notice>
      )}
      {priorSlides && (
        <View style={styles.tight}>
          <Button
            icon={ArrowLeft}
            label={t("Return to slides")}
            disabled={!!progress}
            tone="quiet"
            style={{ alignSelf: "flex-start" }}
            onPress={() => {
              Keyboard.dismiss();
              if (
                title !== priorSlides.song.name ||
                words.raw !== allSections(priorSlides.song) ||
                words.linesPerSlide !== priorSlides.linesPerSlide
              )
                ask("slides");
              else restoreSlides();
            }}
          />
          <Text variant="small" muted>
            {t("Rebuilding replaces the slide breaks and song order.")}
          </Text>
        </View>
      )}
      {showTitle && inEditor && (
        <Field
          inlineEdit
          wrapValue
          label={t("Song title")}
          testID={editTitle ? "title-input" : "song-title"}
          ref={(node) => {
            if (node) inputs.set("title-input", node);
            else inputs.delete("title-input");
          }}
          value={title}
          maxLength={200}
          editable={canType}
          spellCheck={false}
          returnKeyType="next"
          placeholder={song ? undefined : t("Leave blank to use the first line")}
          // Blur precedes the click on the next control. Keep its position
          // stable until the user submits the field or switches tabs.
          onFocus={() => {
            if (song) titleEdit(true);
          }}
          onSubmitEditing={() => {
            titleEdit(false);
            if (!song) rawInput.current?.focus();
          }}
          onChangeText={(value) => {
            const title = value.replace(/\s*\n\s*/g, " ");
            if (words.song) {
              persist({ ...words, title, song: { ...words.song, name: title } });
            } else textEdit({ ...words, title });
          }}
        />
      )}
      {song && (
        <View testID="lyric-tabs">
          <Choices<ViewMode>
            label={t("Song editor")}
            underline
            options={[
              { id: "edit", label: t("Lyrics") },
              { id: "order", label: t("Song order") },
              { id: "preview", label: t("Preview") },
            ]}
            fill
            value={view}
            onChange={(next) => {
              Keyboard.dismiss();
              titleEdit(false);
              if (full) {
                if (next !== "edit") finishText(next);
                return;
              }
              tab(next);
              showMenu(undefined);
            }}
          />
        </View>
      )}
      {!song && (
        <>
          <LyricInput
            input={rawInput}
            value={words.raw}
            disabled={!canType}
            busy={!!reviewing}
            lines={words.linesPerSlide}
            change={(raw, auto) => textEdit({ ...words, raw }, auto)}
            split={(linesPerSlide) => textEdit({ ...words, linesPerSlide })}
            copy={() => void copy(words.raw)}
          />
          {proposal?.existingSongs && (
            <Text>{t("A song with this title already exists. Select it or enter a different title.")}</Text>
          )}
          {proposal?.existingSongs?.map((item) => (
            <Row
              key={item.id}
              label={item.name}
              disabled={!canType}
              onPress={() => void chooseExisting(item)}
            >
              <Text variant="label">{item.name}</Text>
            </Row>
          ))}
          {library && (
            <Notice
              tone="ok"
              action={
                <Button
                  label={t("Use this song")}
                  disabled={!canType}
                  onPress={() => void chooseExisting(library, proposal?.itemGroupOrder)}
                />
              }
            >
              {t("These lyrics match {{title}} in the library.", { title: library.name }) +
                (proposal?.itemGroupOrder?.length ? ` ${t("The card will use the order you entered.")}` : "")}
            </Notice>
          )}
          {missing && (
            <>
              <Text>{t("Check the lyric heading on line {{line}}.", { line: missing.line })}</Text>
              {missing.choices?.map((c) => (
                <Button
                  key={c.reference}
                  label={`${c.reference} · ${c.firstLine}`}
                  onPress={() => {
                    const lines = words.raw.split("\n");
                    lines[missing.line - 1] = c.reference;
                    const next = { ...words, raw: lines.join("\n") };
                    textEdit(next);
                    void refine(next);
                  }}
                />
              ))}
            </>
          )}
        </>
      )}

      {menu && canEdit && !progress && (
        <Sheet
          exitRef={optionsExit}
          title={
            removeTranslation
              ? t("Remove {{language}} translation", { language: t(languageNames[removeTranslation]) })
              : t(
                  pairing
                    ? "Translation language"
                    : menu === "manage"
                      ? "Manage translations"
                      : "Lyric tools",
                )
          }
          step={typeof menu === "string" ? menu : "remove"}
          onBack={removeTranslation ? cancelRemoval : undefined}
          onDismiss={() => {
            showMenu(undefined);
            focusAction(pairing && !folded ? "add-translation" : "lyric-tools", true);
          }}
        >
          {removeTranslation && song ? (
            <>
              <Text>
                {removingLines.length
                  ? t("This deletes {{count}} translated lines from the draft. The original lyrics stay.", {
                      count: removingLines.length,
                    })
                  : t("This removes the new translation from the draft. The original lyrics stay.")}
              </Text>
              <View style={[styles.wrap, { justifyContent: "flex-end" }]}>
                <Button label={t("Cancel")} onPress={cancelRemoval} />
                <Button
                  tone="danger"
                  label={t("Remove")}
                  onPress={() =>
                    finishTool(() => {
                      const groups = song.groups.map((g) => ({
                        ...g,
                        slides: g.slides.map((slide) => {
                          const pair = slide.lyricLanguages;
                          if (!pair) return slide;
                          const translations = pair.translations.filter(
                            (c) => c.language !== removeTranslation,
                          );
                          const primary = pair.primary === removeTranslation ? pair.source : pair.primary;
                          return {
                            ...slide,
                            lyricLanguages: translations.length
                              ? { ...pair, primary, translations }
                              : undefined,
                          };
                        }),
                      }));
                      lastField.current = undefined;
                      persist({ ...words, song: { ...song, groups } });
                      focusAction("selected-section", true);
                    })
                  }
                />
              </View>
            </>
          ) : pairing && canPair && translation && song ? (
            <LanguageOptions
              options={songLanguages(data.planProtocol).filter(
                (code) => code !== translation.original && !translation.used.has(code),
              )}
              select={(target) =>
                finishTool(() => {
                  const { original, pair: existing } = translation;
                  const pairedSong = pairLines(song, original, target);
                  // Preserve authored breaks. Split only overflowing new bilingual slides.
                  const needsRoom =
                    !stored &&
                    !existing &&
                    song.groups.some((g) => g.slides.some((s) => slideLines(s).length > 2));
                  const { song: value, counts: rows } = needsRoom
                    ? dividePairs(pairedSong.song, original, 2)
                    : pairedSong;
                  setEdits([]);
                  setNames([]);
                  const section =
                    value.groups.find((g) => g.id === current?.id && gap(g, rows)) ??
                    value.groups.find((g) => gap(g, rows));
                  const id = section?.id ?? current.id;
                  chooseSection(id);
                  persist({ ...words, song: value, pairedRows: rows }, id);
                  const first = section?.slides.find((s) => s.lyricLanguages);
                  if (first) focusNext(["pair", first.id, target, 0].join("-"));
                })
              }
            />
          ) : menu === "manage" && translation ? (
            <View style={{ gap: 2 }}>
              {translation.pair?.translations.map(({ language }) => (
                <View key={language} style={[styles.row, { paddingLeft: 10, minHeight: 48 }]}>
                  <Text variant="label" style={styles.fill}>
                    {t(languageNames[language])}
                  </Text>
                  {removable.some((c) => c.language === language) && (
                    <Button
                      onlyIcon
                      icon={Trash}
                      tone="quiet"
                      label={t("Remove {{language}} translation", { language: t(languageNames[language]) })}
                      testID={`remove-${language}`}
                      onPress={() => showMenu({ remove: language })}
                    />
                  )}
                </View>
              ))}
              {canPair && (
                <>
                  <View style={styles.line} />
                  <DetailAction
                    icon={Globe}
                    label={t("Add translation")}
                    action={() => showMenu("languages")}
                  />
                </>
              )}
            </View>
          ) : (
            <View style={{ gap: 2 }}>
              {tools && song && (
                <>
                  {removable.length ? (
                    <DetailAction
                      label={t("Manage translations")}
                      icon={Globe}
                      hint={translation?.pair?.translations
                        .map((c) => t(languageNames[c.language]))
                        .join(" · ")}
                      action={() => showMenu("manage")}
                    />
                  ) : (
                    canPair &&
                    folded && (
                      <DetailAction
                        direct
                        label={t("Add translation")}
                        testID="add-translation"
                        icon={Globe}
                        action={() => showMenu("languages")}
                      />
                    )
                  )}
                  {folded && !paired && (
                    <DetailAction
                      direct
                      label={t("Check lyrics")}
                      icon={CheckCircle}
                      disabled={!canReview}
                      testID="refine"
                      action={() => finishTool(() => void refine())}
                    />
                  )}
                  {canType && current && (
                    <DetailAction
                      direct
                      label={
                        current.name
                          ? t("Rename “{{section}}”", { section: current.name })
                          : t("Add lyric heading")
                      }
                      icon={PencilSimple}
                      action={() =>
                        finishTool(() => {
                          naming(true);
                          focusAction("section-name", true);
                        })
                      }
                    />
                  )}
                  {!initialReview && corrections.length > 0 && (
                    <DetailAction
                      direct
                      icon={CheckCircle}
                      label={t("Initial corrections")}
                      action={() =>
                        finishTool(() => {
                          reviewingInitial(true);
                          report(true);
                          summary(t("Automatic corrections · {{count}}", { count: corrections.length }));
                          describeReview("");
                          focusAction("review-outcome", true);
                        })
                      }
                    />
                  )}
                  {!paired && !stored && (
                    <DetailAction
                      direct
                      label={t("Rebuild slides from text")}
                      icon={ArrowLeft}
                      action={() =>
                        finishTool(() => {
                          textEdit({
                            title,
                            initialTitle: words.initialTitle,
                            raw: allSections(song),
                            beforeText: { ...words, song, selected: current?.id },
                            manual: true,
                            linesPerSlide: words.linesPerSlide,
                          });
                          focusAction("raw-lyrics", true);
                        })
                      }
                    />
                  )}
                </>
              )}
              {dirty && (
                <>
                  {hasOptions && <View style={styles.line} />}
                  <DetailAction
                    direct
                    danger
                    icon={Trash}
                    label={discardLabel}
                    action={() =>
                      finishTool(() => {
                        setDiscardFailed(false);
                        ask("active");
                      })
                    }
                  />
                </>
              )}
            </View>
          )}
        </Sheet>
      )}

      {canEdit && inEditor && song && !progress && (marked.length > 0 || outcome !== "") && (
        <Reveal distance={6} style={styles.tight}>
          {!!marked.length && (
            <Button
              label={
                marked.length === 1
                  ? t("View suggestions")
                  : t("{{count}} sections to check", { count: marked.length })
              }
              testID="next-finding"
              icon={WarningCircle}
              onPress={() => {
                const next = marked[(marked.indexOf(current) + 1) % marked.length];
                chooseSection(next.id);
                focusAction("apply-lyric", true, "selected-section");
              }}
            />
          )}
          {!!outcome && !marked.length && (
            <View style={styles.tight}>
              {initialReview && (corrections.length > 0 || reference) ? (
                <Row
                  testID="review-outcome"
                  label={outcome}
                  style={{ backgroundColor: color.panel }}
                  accessibilityState={{ expanded: showReport }}
                  onPress={() => report(!showReport)}
                >
                  <CheckCircle size={18} weight="fill" color={color.brand} />
                  <Text variant="label" style={styles.fill} accessibilityLiveRegion="polite">
                    {outcome}
                  </Text>
                  {width < 330 * scale ? (
                    <Disclosure open={showReport} />
                  ) : (
                    <Text variant="label" tone={color.brand}>
                      {t(showReport ? "Hide" : "Details")}
                    </Text>
                  )}
                </Row>
              ) : (
                <View style={styles.row} testID="review-outcome">
                  <CheckCircle color={color.brand} weight="fill" size={20} />
                  <View style={styles.fill}>
                    <Text variant="label" accessibilityLiveRegion="polite">
                      {outcome}
                    </Text>
                    {!!reference && (
                      <Text muted variant="small">
                        {reference}
                      </Text>
                    )}
                  </View>
                </View>
              )}
              {initialReview && showReport && (
                <Reveal fromOpacity={0.62} distance={5} style={styles.tight}>
                  {!!reference && (
                    <Text muted variant="small">
                      {reference}
                    </Text>
                  )}
                  {corrections.length > 0 && <LyricChanges rows={corrections} />}
                </Reveal>
              )}
            </View>
          )}
        </Reveal>
      )}
      {!reachable && canEdit && <Notice tone="wait">{t("Reconnect to review and save lyrics.")}</Notice>}
      {!!status && <Notice>{status}</Notice>}
      {!!fault && <Notice tone="fault">{fault}</Notice>}
      {inEditor && canEdit && song && (
        <View style={[styles.between, { flexWrap: "wrap", gap: 6 }]}>
          {!paired && (full || source !== undefined || empty || unnamed) ? (
            <Choices
              label={t("Lyrics view")}
              value={full ? "text" : "formatted"}
              disabled={!canType || !!empty || !!unnamed}
              options={[
                { id: "formatted", label: t("Slides") },
                { id: "text", label: t("Full text") },
              ]}
              onChange={(value) => {
                if (value === "text" && !full) {
                  Keyboard.dismiss();
                  naming(false);
                  report(false);
                  setTextMode(true);
                  focusAction("raw-lyrics", true);
                } else if (value === "formatted" && full) finishText("edit");
              }}
            />
          ) : (
            <Text variant="subheading">{t("Song parts")}</Text>
          )}
          {full ? (
            <Text variant="caption" muted style={{ fontVariant: ["tabular-nums"] }}>
              {t("{{sections}} parts · {{slides}} slides", {
                sections: groups.filter((g) => g.slides.some((s) => s.elements.length)).length,
                slides: groups.reduce((n, g) => n + g.slides.filter((s) => s.elements.length).length, 0),
              })}
            </Text>
          ) : (
            <Row
              testID="add-lyric-section"
              label={t("Add song part")}
              disabled={!canType || groups.length >= 120}
              style={{ gap: 4, paddingHorizontal: 1 }}
              onPress={() => {
                Keyboard.dismiss();
                showSections(true);
              }}
            >
              <Plus size={17} weight="bold" color={color.brand} />
              <Text variant="label" tone={color.brand}>
                {t(paired ? "Add" : "Song part")}
              </Text>
            </Row>
          )}
        </View>
      )}
      {song && full ? (
        <Reveal style={styles.tight} distance={5}>
          <LyricInput
            full
            actions={textTools}
            input={rawInput}
            value={source ?? ""}
            busy={false}
            disabled={!canType}
            change={(fullText) => {
              setTextMode(true);
              lastField.current = "raw-lyrics";
              setNames([]);
              setEdits([]);
              persist({ ...words, fullText });
            }}
            split={() => {}}
            copy={() => void copy(source ?? "")}
          />
        </Reveal>
      ) : song && layout && view === "preview" ? (
        <LyricPreview
          draft={song}
          stored={stored}
          unchanged={!!stored && !sharedChange}
          song={layout}
          link={link}
          initial={slideId ?? (selected ? current?.slides[0]?.id : undefined)}
          cursor={cursor}
          edit={
            !canType
              ? undefined
              : (id) => {
                  const group = groups.find((g) => g.slides.some((s) => s.id === id));
                  if (group) {
                    tab("edit");
                    chooseSection(group.id, id);
                    const target = group.slides.find((s) => s.id === id);
                    focusNext(
                      target?.lyricLanguages
                        ? ["pair", id, target.lyricLanguages.source, 0].join("-")
                        : `lyric-slide-${id}`,
                    );
                  }
                }
          }
        />
      ) : song && layout && view === "order" ? (
        <>
          {cardOrder && <SaveStatus />}
          <OrderList
            song={layout}
            link={link}
            editable={!progress && (cardOrder || (canType && (!stored || !!cardLink)))}
            change={(order) => {
              cursor.current = undefined;
              locate(undefined);
              if (cardOrder && cardLink) patch({ presentation: { ...cardLink, groupOrder: order } });
              else persist({ ...words, order, orderCard: cardKey });
            }}
          />
        </>
      ) : song && current ? (
        <Reveal
          style={styles.stack}
          distance={0}
          fromOpacity={0.64}
          scene={paired ? [current.id, ...(translation?.used ?? [])].join("/") : "formatted"}
          duration={motion.transition}
        >
          {paired && translation && translation.total > 0 && (
            <Reveal distance={4} duration={motion.reveal} style={{ gap: 7 }}>
              <View
                testID="translation-progress"
                style={[styles.wrap, { justifyContent: "space-between", rowGap: 2 }]}
              >
                <Text variant="label" accessibilityLiveRegion="polite" tone={color.brand}>
                  {t(incomplete ? "Translation" : "Translation complete")}
                </Text>
                <Text variant="caption" muted style={{ fontVariant: ["tabular-nums"] }}>
                  {t("{{done}} of {{total}} lines", { done: translation.done, total: translation.total })}
                </Text>
              </View>
              <Progress thin tint={color.brand} value={(100 * translation.done) / translation.total} />
            </Reveal>
          )}
          {paired && (
            <View style={[styles.wrap, { gap: 4 }]}>
              {groups.map((group) => {
                const active = group === current;
                const check = flagged(group);
                const complete =
                  !!incomplete &&
                  !translation?.missing.has(group.id) &&
                  group.slides.some((s) => s.lyricLanguages);
                const label = group.name || t("Unlabeled lyrics");
                return (
                  <Row
                    key={group.id}
                    testID={active ? "selected-section" : undefined}
                    label={[label, check ? t("Check this section") : ""].filter(Boolean).join(" · ")}
                    accessibilityHint={complete ? t("Translation complete") : undefined}
                    selected={active}
                    style={{
                      paddingHorizontal: 12,
                      maxWidth: "100%",
                      minHeight: 40,
                      borderRadius: 20,
                      backgroundColor: active ? color.brand : color.panel,
                    }}
                    onPress={() => {
                      Keyboard.dismiss();
                      report(false);
                      chooseSection(group.id);
                    }}
                  >
                    {complete && <Check size={14} weight="bold" color={active ? color.page : color.good} />}
                    {check && <WarningCircle size={16} color={active ? color.page : color.wait} />}
                    <Text variant="label" tone={active ? color.page : color.body}>
                      {label}
                    </Text>
                  </Row>
                );
              })}
            </View>
          )}
          {addingSection && <NewSection groups={groups} close={() => showSections(false)} add={appendPage} />}
          {arranging && (
            <SlideEditor
              group={current}
              deleted={deletedIds}
              protectedIds={stored?.protectedSlideIds}
              canDropPart={groups.length > 1 && additions.includes(current.id)}
              original={stored?.presentation.groups.find((g) => g.id === current.id)}
              close={() => {
                arrange(false);
                focusAction("arrange", true);
              }}
              apply={applySlides}
            />
          )}
          {(paired ? [current] : groups).map((section) => {
            const active = current === section;
            const name = section.name || t("Unlabeled lyrics");
            if (!paired && !section.slides.some((s) => s.elements.length)) return null;
            return (
              <View
                key={section.id}
                testID={["song-part", section.id].join("-")}
                style={
                  paired
                    ? styles.stack
                    : {
                        backgroundColor: color.page,
                        borderWidth: 1,
                        borderColor: color.line,
                        borderRadius: 16,
                        paddingHorizontal: 5,
                        paddingBottom: 6,
                        gap: 1,
                      }
                }
              >
                {!paired && (
                  <View
                    style={[
                      styles.between,
                      {
                        flexWrap: "wrap",
                        gap: 3,
                        marginHorizontal: -5,
                        paddingLeft: 16,
                        paddingRight: 8,
                        paddingVertical: 2,
                        borderTopLeftRadius: 15,
                        borderTopRightRadius: 15,
                        marginBottom: 4,
                        backgroundColor: color.panel,
                        borderBottomWidth: StyleSheet.hairlineWidth,
                        borderBottomColor: color.line,
                      },
                    ]}
                  >
                    <Row
                      label={name}
                      selected={active}
                      testID={active ? "selected-section" : undefined}
                      style={{
                        paddingHorizontal: 0,
                        backgroundColor: "transparent",
                        maxWidth: "100%",
                        flexShrink: 1,
                      }}
                      onPress={() => {
                        Keyboard.dismiss();
                        chooseSection(section.id);
                      }}
                    >
                      <Text
                        variant="subheading"
                        tone={active ? color.brand : color.ink}
                        style={styles.shrink}
                      >
                        {name}
                      </Text>
                      {shorter.has(section.id) && (
                        <Text variant="caption" muted style={styles.shrink}>
                          {t("Short version")}
                        </Text>
                      )}
                      {flagged(section) && <WarningCircle size={16} color={color.wait} />}
                    </Row>
                    {canType && (
                      <View style={[styles.row, { gap: 5 }]}>
                        {
                          <Button
                            label={
                              active
                                ? t("Arrange slides")
                                : t("Arrange slides in {{section}}", { section: name })
                            }
                            icon={Rows}
                            small
                            onlyIcon
                            tone="quiet"
                            testID={active ? "arrange" : undefined}
                            onPress={() => {
                              Keyboard.dismiss();
                              chooseSection(section.id);
                              arrange(true);
                            }}
                          />
                        }
                        <Row
                          testID={active ? "add-lyric-slide" : undefined}
                          label={active ? t("Add slide") : t("Add slide to {{section}}", { section: name })}
                          accessibilityHint={name}
                          onPress={() => appendPage(undefined, section)}
                          style={{ gap: 5, paddingHorizontal: 6 }}
                        >
                          <Plus size={16} color={color.brand} weight="bold" />
                          <Text variant="label" tone={color.brand}>
                            {t("Slide")}
                          </Text>
                        </Row>
                      </View>
                    )}
                  </View>
                )}
                {active && rename && (
                  <Field
                    inlineEdit
                    wrapValue
                    testID="section-name"
                    autoFocus
                    onSubmitEditing={() => naming(false)}
                    label={t("Lyric heading (e.g. Verse 1)")}
                    value={section.name}
                    maxLength={80}
                    editable={canType}
                    onChangeText={(name) => {
                      if (reviewing) stop();
                      setNames(renames.filter((r) => r.groupId !== section.id));
                      changeGroup({ ...section, name });
                    }}
                  />
                )}
                {canType &&
                  !reviewing &&
                  renames
                    .filter((r) => r.groupId === section.id)
                    .map((r) => (
                      <Suggestion
                        key={r.groupId}
                        active={active}
                        song={song}
                        entry={r}
                        choose={(yes) => decide(section, r, yes)}
                      />
                    ))}
                {section.slides.map((slide, index) => {
                  if (!slide.elements.length && !slide.lyricLanguages) return null;
                  const offset = inlinePreview ? (layout?.slideIds.indexOf(slide.id) ?? index) : index;
                  const added = isAdded(slide);
                  const rows = columns(slide, counts);
                  const rowCount = rows[0]?.rows.length ?? 0;
                  const removeRow = rowCount > 1 && rows.every((c) => !c.rows[rowCount - 1].trim());
                  return (
                    <Reveal
                      key={slide.id}
                      style={styles.tight}
                      distance={added ? 5 : 0}
                      duration={added ? motion.reveal : 0}
                    >
                      <View
                        testID={["lyric-slide", slide.id].join("-")}
                        style={paired ? styles.tight : { gap: 2 }}
                      >
                        {!paired && index > 0 && (
                          <View style={[styles.line, { marginVertical: 3, marginHorizontal: 11 }]} />
                        )}
                        {paired && (
                          <View
                            style={[
                              styles.between,
                              index === 0 && canType && !stored && paired ? { minHeight: 36 } : undefined,
                            ]}
                          >
                            <Text variant="caption" muted style={{ fontVariant: ["tabular-nums"] }}>
                              {t("Slide {{page}}", { page: index + 1 })}
                            </Text>
                            <View
                              style={[styles.wrap, { gap: 2, justifyContent: "flex-end", flexShrink: 1 }]}
                            >
                              {paired && index === 0 && canType && (
                                <Button
                                  testID="arrange"
                                  small
                                  tone="quiet"
                                  style={{ paddingHorizontal: 4 }}
                                  icon={Rows}
                                  label={t("Arrange slides")}
                                  disabled={!!reviewing}
                                  onPress={() => {
                                    Keyboard.dismiss();
                                    arrange(true);
                                  }}
                                />
                              )}
                            </View>
                          </View>
                        )}
                        <View
                          style={
                            inlinePreview
                              ? { flexDirection: "row", gap: 20, alignItems: "flex-start" }
                              : undefined
                          }
                        >
                          <View style={inlinePreview ? styles.fill : undefined}>
                            {slide.lyricLanguages ? (
                              <PairedSlide
                                group={section}
                                slide={slide}
                                index={index}
                                inputs={inputs}
                                counts={counts}
                                change={changeGroup}
                                disabled={!canType}
                                report={notify}
                                onFocus={(field) => {
                                  lastField.current = field;
                                  if (cursor.current?.id !== slide.id) cursor.current = undefined;
                                  locate(slide.id);
                                }}
                                advance={(language) => {
                                  const next = groups
                                    .slice(groups.indexOf(section) + 1)
                                    .find((g) => g.slides.some((s) => s.lyricLanguages));
                                  const first = next?.slides.find((s) => s.lyricLanguages);
                                  if (next && first) {
                                    chooseSection(next.id);
                                    focusNext(["pair", first.id, language, 0].join("-"));
                                  } else Keyboard.dismiss();
                                }}
                              />
                            ) : (
                              slide.elements.map((element, i) => {
                                const position = [
                                  section.name || t("Lyrics"),
                                  index + 1,
                                  slide.elements.length > 1 ? i + 1 : "",
                                ]
                                  .filter(Boolean)
                                  .join(" · ");
                                return (
                                  element.text && (
                                    <Field
                                      key={[slide.id, i].join(":")}
                                      ref={(node) => {
                                        if (active && index === 0 && i === 0) rawInput.current = node;
                                        const id = i
                                          ? `lyric-slide-${slide.id}-${i}`
                                          : `lyric-slide-${slide.id}`;
                                        if (node) inputs.set(id, node);
                                        else inputs.delete(id);
                                      }}
                                      label={position}
                                      placeholder={added ? t("Type lyrics…") : undefined}
                                      hiddenLabel
                                      multiline
                                      scrollEnabled={false}
                                      value={element.text.text}
                                      editable={canType}
                                      style={{
                                        lineHeight: 24 * scale,
                                        paddingVertical: 8,
                                        paddingHorizontal: 10,
                                        backgroundColor: focused === slide.id ? color.panel : "transparent",
                                        borderColor: focused === slide.id ? color.focus : "transparent",
                                        minHeight: Math.min(
                                          320,
                                          Math.max(
                                            44,
                                            element.text.text.split("\n").length * 24 * scale + 18,
                                          ),
                                        ),
                                      }}
                                      onFocus={() => {
                                        if (!active) chooseSection(section.id, slide.id);
                                        lastField.current = i
                                          ? `lyric-slide-${slide.id}-${i}`
                                          : `lyric-slide-${slide.id}`;
                                        if (cursor.current?.id !== slide.id) cursor.current = undefined;
                                        locate(slide.id);
                                        focusSlide(slide.id);
                                      }}
                                      onBlur={() => focusSlide(undefined)}
                                      onChangeText={(value) => {
                                        setEdits(edits.filter((e) => e.slideId !== slide.id));
                                        changeGroup(
                                          changeSlide(section, slide.id, (s) => changeText(s, i, value)),
                                        );
                                      }}
                                    />
                                  )
                                );
                              })
                            )}
                          </View>
                          {inlinePreview && layout && (
                            <View style={{ width: "37%" }}>
                              <SlideCanvas text={layout.slides[offset].text} />
                            </View>
                          )}
                        </View>
                        {canType &&
                          added &&
                          slide.lyricLanguages &&
                          (removeRow ||
                            (rowCount < (slide.lyricLanguages.pairsPerSlide || 2) &&
                              rows.every((c) => c.rows.every((r) => r.trim())))) && (
                            <Button
                              small
                              tone="quiet"
                              icon={removeRow ? undefined : Plus}
                              style={{ alignSelf: "flex-start" }}
                              label={t(removeRow ? "Remove empty line" : "Add line")}
                              onPress={() => {
                                if (!removeRow && slide.lyricLanguages)
                                  focusNext(
                                    ["pair", slide.id, slide.lyricLanguages.source, rowCount].join("-"),
                                  );
                                persist(
                                  {
                                    ...words,
                                    pairedRows: { ...counts, [slide.id]: rowCount + (removeRow ? -1 : 1) },
                                  },
                                  section.id,
                                );
                              }}
                            />
                          )}
                        {canType &&
                          !reviewing &&
                          edits
                            .filter((c) => c.slideId === slide.id)
                            .map((c) => (
                              <Suggestion
                                key={[c.slideId, c.element, c.at, c.before, c.after].join("/")}
                                entry={c}
                                active={active}
                                choose={(yes) => decide(section, c, yes)}
                              />
                            ))}
                      </View>
                    </Reveal>
                  );
                })}
              </View>
            );
          })}
          {paired && canType && (
            <Row
              testID="add-lyric-slide"
              label={t("Add slide")}
              accessibilityHint={current.name}
              style={{ paddingHorizontal: 3, gap: 7 }}
              onPress={() => appendPage()}
            >
              <Plus size={19} color={color.brand} weight="bold" />
              <Text variant="label" tone={color.brand}>
                {t("Add slide")}
              </Text>
              <View
                style={{
                  flex: 1,
                  height: StyleSheet.hairlineWidth,
                  backgroundColor: color.line,
                  marginLeft: 7,
                }}
              />
            </Row>
          )}
          {!data.confirmed && canEdit && !data.libraryQueue && (
            <Notice tone="wait">{t("Connect the booth to save lyrics.")}</Notice>
          )}
          {stored?.queued && !issue && !dirty && (
            <Text muted variant="small">
              {t("Saved in myPlan · Waiting for the booth")}
            </Text>
          )}
        </Reveal>
      ) : song ? (
        <Text muted>{t("No lyrics for this song.")}</Text>
      ) : null}
      {!!plain.trim() && song && !canEdit && !pairing && (
        <Button
          label={t("Copy lyrics")}
          icon={Copy}
          tone="quiet"
          disabled={!!saving}
          onPress={() => void copy(plain)}
        />
      )}
      {resolve && issue === "changed" && (
        <Button
          label={t("Use booth lyrics")}
          disabled={!!saving || !reachable}
          onPress={() => ask("booth")}
        />
      )}
      {!!copied && (
        <Text variant="small" accessibilityLiveRegion="polite">
          {copied}
        </Text>
      )}
      {compare && stored && (
        <LyricMerge
          current={
            compare === "queued" && stored.comparison ? stored.comparison.presentation : stored.presentation
          }
          draft={compare === "local" ? (earlierCopy.value.song ?? stored.presentation) : stored.presentation}
          queued={compare === "queued"}
          close={() => {
            comparing(undefined);
            focusAction("compare-lyrics", true);
          }}
          apply={async (merged) => {
            if (compare === "queued") {
              comparing(undefined);
              void save(false, merged);
              return;
            }
            const prior = await currentCopy(earlierCopy).catch(() => undefined);
            comparing(undefined);
            if (!prior) {
              fail(t("This form changed in another tab. Reopen the rundown."));
              return;
            }
            reset();
            const section = merged.groups.find((g) => g.id === prior.selected)?.id ?? merged.groups[0]?.id;
            resume(earlierCopy);
            const next = {
              ...prior,
              song: merged,
              title: merged.name,
              selected: section,
              pairedRows: undefined,
            };
            setWords(next);
            mark(true);
            saveDraft(next, section);
            select(section);
            queue(other.slice(1));
            expose(false);
            tab("edit");
            focusAction("song-title", true);
          }}
        />
      )}
      {publishing && stored && song && (
        <LibraryChanges
          before={stored.presentation}
          deleted={deletedIds}
          after={song}
          disabled={!ready}
          cancel={() => {
            publish(false);
            focusAction("save-lyrics", true);
          }}
          save={() => {
            publish(false);
            void save();
          }}
        />
      )}
      {confirmation}
    </>
  );
}
