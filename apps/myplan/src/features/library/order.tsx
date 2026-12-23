import { type ReactNode, useContext, useMemo, useRef, useState } from "react";
import { View } from "react-native";
import Animated, { clamp, measure, useAnimatedStyle } from "react-native-reanimated";
import Sortable, { useCommonValuesContext, useItemContext } from "react-native-sortables";
import { Choices } from "@/components/choices";
import { Button, Notice, Row, styles, Text } from "@/components/controls";
import { Copy, DotsSixVertical, Plus, Stack, Trash } from "@/components/icons";
import { SheetViewport, useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Sheet, type SheetExit } from "@/components/sheet";
import { usePlan } from "@/features/rundowns/edit";
import { locked, playbackOrder, playbackSections } from "@/features/rundowns/model";
import { SaveStatus } from "@/features/rundowns/save-status";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { focusAction } from "@/platform/focus";
import { feedback } from "@/platform/haptics";
import { rowKeys, useDragCancel } from "@/platform/keyboard";
import type { LibrarySlides, Link } from "@/services/api/routes";
import { useDisplay } from "@/theme/display";
import { color, radius } from "@/theme/tokens";
import { LyricPreview, type PreviewCursor } from "./lyric-preview";
import { SlidePlaceholder, useSlides } from "./preview";
import { SongPosition } from "./song-position";

// A cached booth copy may contain slides without an editable lyric document.
export function SavedSlides({ start }: { start: "order" | "preview" }) {
  const { active, editable, patch } = usePlan();
  const t = useT();
  const [view, tab] = useState(start);
  const cursor = useRef<PreviewCursor | undefined>(undefined);
  const link = active?.presentation;
  const query = useSlides(link?.presentationId ?? "");
  const song = query.data;
  if (query.isError)
    return (
      <Notice tone="fault" action={<Button label={t("Try again")} onPress={() => void query.refetch()} />}>
        {problem(query.error)}
      </Notice>
    );
  if (!song) return query.isEnabled ? <SlidePlaceholder /> : <Text muted>{t("Preview unavailable")}</Text>;
  if (!active || !link) return null;
  const writable = editable && !locked(active);
  return (
    <>
      <Text variant="subheading">{song.title}</Text>
      <Choices<"order" | "preview">
        underline
        fill
        label={t("Song editor")}
        value={view}
        onChange={tab}
        options={[
          { id: "order", label: t("Song order") },
          { id: "preview", label: t("Preview") },
        ]}
      />
      {view === "preview" ? (
        <LyricPreview song={song} link={link} unchanged cursor={cursor} />
      ) : (
        <>
          {writable && <SaveStatus />}
          <OrderList
            song={song}
            link={link}
            editable={writable}
            change={(groupOrder) => {
              cursor.current = undefined;
              patch({ presentation: { ...link, groupOrder } });
            }}
          />
        </>
      )}
    </>
  );
}

function OrderRow({ children, bottom }: { children: ReactNode; bottom: number }) {
  const { isActive } = useItemContext();
  const { activeItemPosition, activeItemDimensions, containerRef } = useCommonValuesContext();
  const { scroll } = useContext(SheetViewport);
  const floating = useAnimatedStyle(() => {
    if (!isActive.value) return { boxShadow: [], transform: [{ translateY: 0 }] };
    // Keep the section title above the pinned actions, even if the finger
    // continues into the footer. Sortables still tracks the full gesture.
    const list = measure(containerRef);
    const viewport = scroll && measure(scroll);
    const position = activeItemPosition.value;
    let translateY = 0;
    if (viewport && list && position) {
      const top = list.pageY + position.y - viewport.pageY;
      const visible = Math.min(activeItemDimensions.value?.height ?? 80, 90);
      const limit = Math.max(0, viewport.height - bottom - visible);
      translateY = clamp(top, 0, limit) - top;
    }
    return { boxShadow: "0 5px 16px #0d302826, 0 1px 3px #0d30281a", transform: [{ translateY }] };
  });
  return (
    <Animated.View
      testID="reorder-row"
      style={[{ paddingVertical: 2, backgroundColor: color.page, borderRadius: radius.control }, floating]}
    >
      {children}
    </Animated.View>
  );
}

function moved<T>(items: T[], from: number, to: number) {
  const result = [...items];
  result.splice(to, 0, ...result.splice(from, 1));
  return result;
}

export function OrderList({
  song,
  link,
  editable,
  change,
}: {
  song: LibrarySlides;
  link?: Link;
  editable: boolean;
  change: (groupOrder: string[]) => void;
}) {
  const t = useT();
  const order = playbackOrder(song, link);
  const ids = order.groups.map((g) => g.id);
  const occurrences = new Map<string, number>();
  for (const id of ids) occurrences.set(id, (occurrences.get(id) ?? 0) + 1);
  const unused = song.groups.filter((g) => !occurrences.has(g.id));

  const { width, scale } = useLayout();
  const compact = width < 372 * scale;
  const narrow = width < 330 * scale;
  const marker = Math.round((ids.length > 99 ? 34 : 28) * scale);
  const inset = marker + 20;
  const sections = playbackSections(song, link);
  const total = sections.reduce((count, s) => count + s.slides.length, 0);
  // A booth range can omit, merge or reorder sections. Only label ranges
  // when each row still maps to its own occurrence in the preview.
  const showPages = !link?.slideRange && sections.length === ids.length;
  const { reduced } = useDisplay();
  const { scroll, bottom } = useContext(SheetViewport);
  const indices = useMemo(() => Array.from({ length: ids.length }, (_, i) => i), [ids.length]);
  // Track occurrences locally. Two verses can share an ID and even trade
  // places. Recounting them on drop would remount the open verse's actions.
  const [movedKeys, identify] = useState<string[]>();
  const keys = useMemo(
    () => (movedKeys?.length === indices.length ? movedKeys : indices.map(String)),
    [movedKeys, indices],
  );
  const dragging = useRef(false);
  const [cycle, reset] = useState(0);
  const [preview, project] = useState<Record<string, number>>();
  useDragCancel(() => {
    if (!dragging.current) return false;
    dragging.current = false;
    project(undefined);
    reset((n) => n + 1);
    return true;
  });
  const sequence = preview ? [...indices].sort((a, b) => preview[keys[a]] - preview[keys[b]]) : indices;
  const labels: { position: number; first: number; end: number }[] = [];
  let endSlide = 0;
  sequence.forEach((i, n) => {
    const first = endSlide + 1;
    endSlide += sections[i]?.slides.length ?? 0;
    labels[i] = { position: n + 1, first, end: endSlide };
  });
  const [at, select] = useState<number>();
  const picker = useRef<SheetExit>(null);
  const [insert, place] = useState<number>();
  const [error, warn] = useState("");
  function apply(groupOrder: string[], next?: number, nextKeys?: string[]) {
    if (!editable || groupOrder.length > 150) return;
    if (link?.slideRange && !playbackSections(song, { ...link, groupOrder }).length) {
      if (nextKeys) reset((n) => n + 1);
      warn(t("Keep the sections that contain the slides selected in myPresenter."));
      return;
    }
    warn("");
    identify(nextKeys);
    change(groupOrder);
    select(next);
    place(undefined);
  }
  function move(from: number, to: number) {
    if (from === to || from < 0 || from >= ids.length || to < 0 || to >= ids.length) return;
    const selected = at === undefined ? undefined : moved(indices, from, to).indexOf(at);
    apply(moved(ids, from, to), selected, moved(keys, from, to));
  }
  function location(index: number) {
    const before = order.groups[index - 1]?.name || t("Unlabeled lyrics");
    const after = order.groups[index]?.name || t("Unlabeled lyrics");
    if (index === 0) return t("At the start");
    return index === ids.length
      ? t("At the end, after {{before}}", { before })
      : t("Between {{before}} and {{after}}", { before, after });
  }
  const add = (index: number) => {
    const end = index === ids.length;
    const label = t(end ? (ids.length ? "Add at the end" : "Add section") : "Insert here");
    const disabled = ids.length >= 150;
    return (
      <Row
        label={label}
        testID={end ? "append-section" : "insert-section"}
        accessibilityHint={location(index)}
        disabled={disabled}
        onPress={() => place(index)}
        style={{ paddingHorizontal: 6, marginHorizontal: -6, gap: 20, paddingVertical: 6 }}
      >
        <View
          style={{
            width: marker,
            height: marker,
            justifyContent: "center",
            alignItems: "center",
            backgroundColor: color.page,
            borderRadius: marker / 2,
          }}
        >
          <Plus size={20} weight="bold" color={color.brand} />
        </View>
        <Text variant="label" tone={color.brand}>
          {label}
        </Text>
        {!end && <View style={[styles.line, styles.grow]} />}
      </Row>
    );
  };
  return (
    <View style={{ gap: 10 }}>
      <View style={[styles.wrap, { justifyContent: "space-between", rowGap: 2, paddingTop: 4 }]}>
        <Text variant="subheading" accessibilityRole="header">
          {t("Order for this card")}
        </Text>
        <View style={[styles.row, { gap: 5 }]}>
          <Stack size={17} color={color.muted} />
          <Text variant="small" muted>
            {total === 1 ? t("1 slide") : t("{{count}} slides", { count: total })}
          </Text>
        </View>
      </View>
      {!!error && <Notice tone="fault">{error}</Notice>}
      {order.missing && (
        <Notice tone="wait">
          {t("A section was removed from the library. Check the order before saving.")}
        </Notice>
      )}
      <View>
        <Sortable.Grid
          key={cycle}
          data={keys}
          columns={1}
          customHandle
          sortEnabled={editable && ids.length > 1}
          keyExtractor={(key) => key}
          dragActivationDelay={0}
          dragActivationFailOffset={44}
          enableActiveItemSnap={false}
          overDrag="none"
          activeItemScale={reduced ? 1 : 1.015}
          activeItemShadowOpacity={0}
          scrollableRef={scroll}
          autoScrollActivationOffset={[60, 60 + bottom]}
          autoScrollMaxVelocity={620}
          autoScrollInterval={32}
          animateScrollTo={false}
          autoScrollMaxOverscroll={[0, 72 + bottom]}
          inactiveItemOpacity={1}
          activationAnimationDuration={reduced ? 0 : 100}
          dropAnimationDuration={reduced ? 0 : 150}
          itemsLayoutTransitionMode="reorder"
          itemEntering={null}
          itemExiting={null}
          onDragStart={() => {
            dragging.current = true;
            feedback("drag");
          }}
          onOrderChange={({ keyToIndex }) => {
            if (!dragging.current) return;
            feedback("select");
            project(keyToIndex);
          }}
          onDragEnd={({ fromIndex, toIndex }) => {
            if (!dragging.current) return;
            dragging.current = false;
            project(undefined);
            move(fromIndex, toIndex);
          }}
          renderItem={({ index: i, item: key }) => {
            const group = order.groups[i];
            const name = group.name || t("Unlabeled lyrics");
            const active = i === at;
            const last = i + 1 === ids.length;
            const text = (showPages ? sections[i].slides[0]?.text : song.slides[group.start]?.text)?.trim();
            const { position, first, end } = labels[i];
            const pages = !showPages
              ? undefined
              : end === first
                ? t("Slide {{page}}", { page: first })
                : t("Slides {{first}}–{{last}}", { first, last: end });
            return (
              <OrderRow bottom={bottom}>
                {(i > 0 || !last || editable) && (
                  <View
                    pointerEvents="none"
                    style={{
                      position: "absolute",
                      width: 1,
                      backgroundColor: color.line,
                      left: Math.floor(marker / 2),
                      top: i === 0 ? 12 + marker / 2 : -2,
                      ...(last && !editable ? { height: 14 + marker / 2 } : { bottom: -2 }),
                    }}
                  />
                )}
                <View>
                  {active && (
                    <View
                      pointerEvents="none"
                      style={{
                        position: "absolute",
                        top: 0,
                        bottom: 0,
                        left: marker + 7,
                        right: 0,
                        backgroundColor: color.panel,
                        borderRadius: 15,
                        borderWidth: 1,
                        borderColor: color.line,
                      }}
                    />
                  )}
                  <View style={{ flexDirection: "row", alignItems: "flex-start" }}>
                    <Row
                      style={{
                        flex: 1,
                        alignItems: "flex-start",
                        marginLeft: -6,
                        paddingLeft: 6,
                        paddingRight: 2,
                        paddingVertical: 12,
                        gap: 20,
                        ...(active ? { backgroundColor: "transparent" } : {}),
                      }}
                      testID={active ? "chosen-song-section" : ["song-section", i].join("-")}
                      accessibilityHint={[pages, text?.split(/\r?\n/, 1)[0]].filter(Boolean).join(" · ")}
                      label={[i + 1, name].join(". ")}
                      accessibilityState={{ expanded: at === i }}
                      accessibilityActions={
                        editable
                          ? [
                              ...(i > 0 ? [{ name: "moveUp", label: t("Move up") }] : []),
                              ...(i + 1 < ids.length ? [{ name: "moveDown", label: t("Move down") }] : []),
                            ]
                          : undefined
                      }
                      onAccessibilityAction={({ nativeEvent: { actionName } }) => {
                        if (actionName === "moveUp") move(i, i - 1);
                        if (actionName === "moveDown") move(i, i + 1);
                      }}
                      {...(editable && rowKeys((by) => move(i, i + by)))}
                      onPress={() => select(at === i ? undefined : i)}
                    >
                      <SongPosition value={position} size={marker} active={active} />
                      <View style={[styles.fill, { gap: 3, paddingTop: 2 }]}>
                        <View
                          style={{
                            flexDirection: narrow ? "column" : "row",
                            gap: narrow ? 1 : 10,
                            alignItems: narrow ? "flex-start" : "center",
                          }}
                        >
                          <Text
                            variant="subheading"
                            tone={active ? color.brand : color.ink}
                            numberOfLines={active ? undefined : 2}
                            style={styles.grow}
                          >
                            {name}
                          </Text>
                          {!!pages && (
                            <Text
                              muted
                              variant="caption"
                              style={{ flexShrink: narrow ? 1 : 0, fontVariant: ["tabular-nums"] }}
                            >
                              {pages}
                            </Text>
                          )}
                        </View>
                        {!!text && (
                          <Text
                            tone={active ? color.body : color.muted}
                            variant="body"
                            numberOfLines={active ? 4 : 1}
                          >
                            {active ? text : text.split(/\r?\n/, 1)[0]}
                          </Text>
                        )}
                      </View>
                    </Row>
                    {editable && ids.length > 1 && (
                      <View style={{ paddingTop: 4 }}>
                        <Sortable.Handle>
                          <View
                            testID={["drag", key].join("-")}
                            style={{ width: 44, height: 44, alignItems: "center", justifyContent: "center" }}
                          >
                            <DotsSixVertical size={20} color={color.muted} weight="bold" />
                          </View>
                        </Sortable.Handle>
                      </View>
                    )}
                  </View>
                  {active && editable && (
                    <Reveal distance={3} duration={130} style={{ marginLeft: inset - 5, marginRight: 9 }}>
                      <View style={{ height: 1, backgroundColor: color.line, marginHorizontal: 5 }} />
                      <View style={[styles.wrap, { gap: compact ? 0 : 6, paddingVertical: 2 }]}>
                        <Button
                          small
                          tone="quiet"
                          icon={Copy}
                          label={t("Repeat")}
                          disabled={ids.length >= 150}
                          style={{ paddingHorizontal: 5, minHeight: 40 }}
                          onPress={() => {
                            apply([...ids.slice(0, i + 1), group.id, ...ids.slice(i + 1)], i + 1);
                            focusAction("chosen-song-section", true);
                          }}
                        />
                        {!compact && <View style={{ width: 1, height: 15, backgroundColor: color.edge }} />}
                        <Button
                          small
                          tone="quiet"
                          icon={Trash}
                          onlyIcon={compact}
                          style={{
                            marginLeft: compact ? "auto" : 0,
                            paddingHorizontal: 5,
                            minWidth: 42,
                            minHeight: 40,
                          }}
                          label={t("Remove from order")}
                          disabled={ids.length < 2}
                          onPress={() => {
                            apply(ids.filter((_, pos) => pos !== i));
                            focusAction(["song-section", Math.min(i, ids.length - 2)].join("-"), true);
                          }}
                        />
                      </View>
                    </Reveal>
                  )}
                </View>
                {active && editable && !last && add(i + 1)}
              </OrderRow>
            );
          }}
        />
        {editable && add(ids.length)}
      </View>
      {unused.length > 0 && (
        <View style={[styles.tight, { borderTopWidth: 1, borderColor: color.line, paddingTop: 12 }]}>
          <Text variant="label" muted>
            {t("Not in this order")}
          </Text>
          <View style={[styles.wrap, { gap: 6 }]}>
            {unused.map((part) => (
              <Text
                key={part.id}
                variant="small"
                style={{
                  paddingVertical: 5,
                  paddingHorizontal: 10,
                  borderWidth: 1,
                  borderColor: color.line,
                  borderRadius: 8,
                }}
              >
                {part.name || t("Song part")}
              </Text>
            ))}
          </View>
        </View>
      )}
      {insert !== undefined && (
        <Sheet
          exitRef={picker}
          title={t("Choose a song part")}
          onDismiss={() => {
            place(undefined);
            focusAction(insert === ids.length ? "append-section" : "insert-section", true);
          }}
        >
          <View style={[styles.row, { gap: 12 }]}>
            <SongPosition value={insert + 1} active size={marker} />
            <Text
              style={styles.fill}
              tone={color.brand}
              variant="label"
              accessibilityLabel={[t("Position {{n}}", { n: insert + 1 }), location(insert)].join(" · ")}
            >
              {location(insert)}
            </Text>
          </View>
          <View style={styles.line} />
          <View style={{ gap: 2 }}>
            {song.groups.map((g) => (
              <Row
                label={g.name || t("Unlabeled lyrics")}
                key={g.id}
                onPress={() =>
                  picker.current?.(() => {
                    place(undefined);
                    apply([...ids.slice(0, insert), g.id, ...ids.slice(insert)], insert);
                    focusAction("chosen-song-section", true);
                  })
                }
              >
                <View style={styles.fill}>
                  <Text variant="item">{g.name || t("Unlabeled lyrics")}</Text>
                  <Text muted variant="small">
                    {song.slides[g.start]?.text?.split(/\r?\n/, 1)[0]}
                  </Text>
                </View>
                {occurrences.has(g.id) && (
                  <Text variant="caption" muted>
                    {t("Used {{count}}×", { count: occurrences.get(g.id) ?? 0 })}
                  </Text>
                )}
                <Plus color={color.brand} size={19} />
              </Row>
            ))}
          </View>
        </Sheet>
      )}
      {editable && !!link?.groupOrder?.length && (
        <Button tone="quiet" label={t("Use original song order")} onPress={() => apply([])} />
      )}
    </View>
  );
}
