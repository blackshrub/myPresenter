import { type ReactNode, useLayoutEffect, useState } from "react";
import { Text as NativeText, View } from "react-native";
import Animated from "react-native-reanimated";
import { Choices } from "@/components/choices";
import { Button, Row, styles, Text } from "@/components/controls";
import { CaretLeft, CaretRight, PencilSimple, WarningCircle } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Progress } from "@/components/progress";
import { usePlan } from "@/features/rundowns/edit";
import { playbackSections } from "@/features/rundowns/model";
import { useT } from "@/i18n";
import { usePageKeys } from "@/platform/keyboard";
import type { LibrarySlides, Link, Song, SongSlide, StoredSong } from "@/services/api/routes";
import { useDisplay } from "@/theme/display";
import { color, font, radius } from "@/theme/tokens";
import { previewCard, useSlideFrame } from "./preview";
import { SongPosition } from "./song-position";

// The draft has no rendered output yet. Preserve the prepared line boundaries
// and fit the entire page, including wide CJK characters and translations.
function widthOf(text: string) {
  let units = 0;
  for (const c of text)
    units += /[\u3000-\u9fff\uff00-\uffff]/.test(c)
      ? 1.05
      : /[ iltfI.,:!']/u.test(c)
        ? 0.34
        : /[MWmw@%]/.test(c)
          ? 0.96
          : /[A-Z]/.test(c)
            ? 0.76
            : 0.61;
  return units;
}

function measureLyrics(text: string, aspectRatio = 16 / 9) {
  const lines = text.split("\n");
  const secondary = (value: string) => /^(\(.*\)|（.*）)$/.test(value);
  const units = lines.map((v) => (secondary(v) ? 0.78 : 1));
  const widest = Math.max(1, ...lines.map((v, i) => widthOf(v) * units[i]));
  const height = units.reduce((a, b) => a + b, 0);
  const size = Math.min(0.082, 0.88 / widest, (0.34 / height) * Math.min(1, 16 / 9 / aspectRatio));
  // Estimate from the same 16:9 canvas. The booth can also report a measured overflow.
  const warning =
    height > 6
      ? "dense"
      : widest > 36
        ? "long"
        : units.includes(0.78) && size * 0.78 < 0.026
          ? "translation"
          : undefined;
  return { lines, secondary, units, size, warning };
}

function LyricFrame({
  text,
  position,
  page,
  index,
  stored,
  library,
  unchanged,
}: {
  text: string;
  position: string;
  page?: SongSlide;
  index: number;
  stored?: StoredSong;
  library?: { id: string; song: LibrarySlides };
  unchanged: boolean;
}) {
  const t = useT();
  const { active, confirmed, booth, data, live } = usePlan();
  const [screen, select] = useState("");
  const targets = library?.song.screens ?? data.lyricScreens ?? [];
  const target = targets.find((s) => s.id === screen) ?? targets[0];
  const words = page?.elements.map((e) => e.text?.text ?? "") ?? [];
  const pair = page?.lyricLanguages;
  const languages = pair && { source: pair.source, primary: pair.primary, translations: pair.translations };
  const complete =
    !pair ||
    [...words, ...pair.translations.map((x) => x.text)].every(
      (v) => v.trim() && v.split("\n").every((s) => s.trim()),
    );
  // The booth still has the saved layout until publication. A new cue
  // previews with the house template, never with the next cue's layers.
  const original = library
    ? index
    : (stored?.presentation.groups.flatMap((g) => g.slides).findIndex((p) => p.id === page?.id) ?? -1);
  const saved = library
    ? { presentation: library.id, revision: library.song.revision }
    : stored && !stored.queued && original >= 0
      ? { presentation: stored.presentation.id, revision: stored.revision }
      : undefined;
  const card =
    saved && active && data.features.includes("cardPreview")
      ? previewCard(confirmed, active.id, saved.presentation)
      : undefined;
  const lyric =
    !unchanged && data.features.includes("lyricPreview") && words.length && complete
      ? { words, languages }
      : undefined;
  const available =
    !live &&
    (!stored || (!stored.queued && stored.epoch === data.epoch)) &&
    (!!library || (!!page && (!!lyric || (!!saved && unchanged))));
  const frame = useSlideFrame(
    target,
    available ? { ...saved, card, index: saved ? original : 0, lyric } : undefined,
  );
  const enabled = frame.isEnabled;
  const { reduced } = useDisplay();
  const [loaded, show] = useState<string>();
  const [failed, reject] = useState<string>();
  const image = enabled && !frame.isError && frame.data?.uri !== failed ? frame.data : undefined;
  const actual = image?.uri === loaded ? image : undefined;
  const warning = measureLyrics(text).warning;
  const hint = actual?.warnings.includes("textTooLarge")
    ? t("Check the text size. Some text can extend past the screen.")
    : warning === "dense"
      ? t("Too many lines. Split this slide.")
      : warning === "translation"
        ? t("The translation may be hard to read. Use fewer lines.")
        : warning === "long"
          ? t("A long line may be hard to read. Shorten it or split the slide.")
          : undefined;
  return (
    <>
      {enabled && targets.length > 1 && (
        <Choices
          label={t("Preview screen")}
          options={targets.map((x) => ({ id: x.id, label: x.name }))}
          value={target.id}
          onChange={select}
        />
      )}
      <SlideCanvas
        text={text}
        position={position}
        aspectRatio={enabled ? target.width / target.height : undefined}
      >
        {image && (
          <Animated.Image
            key={`${target.id}-${index}`}
            testID="booth-lyric-frame"
            aria-hidden
            source={{ uri: image.uri }}
            onLoad={() => show(image.uri)}
            onError={() => reject(image.uri)}
            resizeMode="contain"
            style={{
              position: "absolute",
              width: "100%",
              height: "100%",
              backgroundColor: color.page,
              opacity: actual ? 1 : 0,
              transitionProperty: "opacity",
              transitionDuration: reduced ? 0 : 160,
            }}
          />
        )}
      </SlideCanvas>
      <Text muted variant="small" testID="lyric-render-source">
        {actual
          ? [booth.name, target.name].join(" · ")
          : enabled && (frame.isFetching || image)
            ? t("Preparing slide…")
            : t("Estimated preview")}
      </Text>
      {!!hint && (
        <View style={styles.row}>
          <WarningCircle size={18} color={color.wait} />
          <Text variant="small" style={styles.fill} tone={color.wait}>
            {hint}
          </Text>
        </View>
      )}
      {actual?.warnings.includes("missingFonts") && (
        <Text tone={color.wait} variant="small">
          {t("myPresenter used a substitute font. Ask the operator to check the slide.")}
        </Text>
      )}
      {actual?.warnings.includes("mediaMissing") && (
        <Text tone={color.wait} variant="small">
          {t("Media missing at the booth. Ask the operator to check the file.")}
        </Text>
      )}
    </>
  );
}

export function SlideCanvas({
  text,
  position,
  aspectRatio = 16 / 9,
  children,
}: {
  text: string;
  position?: string;
  aspectRatio?: number;
  children?: ReactNode;
}) {
  const [width, measure] = useState(0);
  const { scale } = useLayout();
  const { lines, secondary, units, size: relative } = measureLyrics(text, aspectRatio);
  const size = width * relative;
  return (
    <>
      <View
        testID={position ? "lyric-frame" : "inline-frame"}
        accessible={!!position}
        aria-hidden={!position}
        accessibilityLabel={position ? [position, text].join(" · ") : undefined}
        onLayout={(e) => measure(e.nativeEvent.layout.width)}
        style={{
          width: "100%",
          aspectRatio,
          borderWidth: 1,
          borderColor: color.edge,
          borderRadius: radius.field,
          backgroundColor: color.page,
          justifyContent: "center",
          alignItems: "stretch",
          overflow: "hidden",
        }}
      >
        {width > 0 &&
          lines.map((line, i) => (
            <NativeText
              key={[line, i].join(":")}
              allowFontScaling={false}
              numberOfLines={1}
              adjustsFontSizeToFit
              style={{
                textAlign: "center",
                fontFamily: font,
                color: secondary(line) ? color.body : color.ink,
                fontWeight: secondary(line) ? "400" : "600",
                fontSize: size * units[i],
                lineHeight: size * units[i] * 1.26,
              }}
            >
              {line}
            </NativeText>
          ))}
        {children}
      </View>

      {position && size > 0 && size < 13 * scale && <Text selectable>{text}</Text>}
    </>
  );
}

export type PreviewCursor = { id: string; page: number };
export function LyricPreview({
  song,
  draft,
  stored,
  unchanged,
  link,
  initial,
  cursor,
  edit,
}: {
  song: LibrarySlides;
  draft?: Song;
  stored?: StoredSong;
  unchanged: boolean;
  link: Link;
  initial?: string;
  cursor: React.RefObject<PreviewCursor | undefined>;
  edit?: (id: string) => void;
}) {
  const t = useT();
  const { width: screen, height, scale } = useLayout();
  const wide = screen >= 745 * scale;
  const narrow = screen < 310 * scale;
  const sections = playbackSections(song, link);
  const pages = sections.flatMap((g) => g.slides);
  const [at, turn] = useState(() => {
    const last = cursor.current;
    if (last && song.slideIds[pages[last.page]?.index] === last.id) return last.page;
    return Math.max(
      0,
      pages.findIndex((s) => song.slideIds[s.index] === initial),
    );
  });
  const current = Math.min(at, pages.length - 1);
  const page = pages[current];
  const id = page && song.slideIds[page.index];
  useLayoutEffect(() => {
    if (id) cursor.current = { id, page: current };
  }, [cursor, current, id]);
  const keys = usePageKeys((by) => {
    if (pages[current + by]) turn(current + by);
  });
  if (!page) return <Text muted>{t("There are no slides to show.")}</Text>;
  const position = t("Slide {{page}} of {{count}}", { page: current + 1, count: pages.length });
  let start = 0;
  return (
    <View
      style={[styles.stack, wide && { flexDirection: "row", alignItems: "flex-start", gap: 24 }]}
      {...keys}
    >
      <View style={[{ gap: 8 }, wide && { flex: 1, maxWidth: Math.max(416, ((height - 441) * 16) / 9) }]}>
        <View style={[styles.wrap, { justifyContent: "space-between" }]}>
          <Text testID="slide-section" variant="subheading">
            {page.section || t("Lyrics")}
          </Text>
          {edit && (
            <Button
              tone="quiet"
              small
              icon={PencilSimple}
              label={t("Edit this slide")}
              onPress={() => edit(song.slideIds[page.index])}
            />
          )}
        </View>
        <Reveal
          style={{ gap: 8 }}
          scene={String(current)}
          horizontal
          distance={6}
          duration={155}
          fromOpacity={0.68}
        >
          <LyricFrame
            text={page.text}
            position={[position, page.section].join(" · ")}
            index={page.index}
            page={draft?.groups.flatMap((g) => g.slides)[page.index]}
            stored={stored}
            library={
              !draft && unchanged && link.presentationId ? { id: link.presentationId, song } : undefined
            }
            unchanged={unchanged}
          />
        </Reveal>
        {pages.length > 1 && (
          <>
            <Progress thin tint={color.brand} value={(100 * (current + 1)) / pages.length} />
            <View style={styles.between}>
              <Button
                tone="secondary"
                style={{ borderRadius: 24 }}
                icon={CaretLeft}
                onlyIcon
                label={t("Previous slide")}
                disabled={!current}
                onPress={() => turn(current - 1)}
              />
              <Text
                variant="label"
                accessibilityLiveRegion="polite"
                style={{ textAlign: "center", fontVariant: ["tabular-nums"] }}
              >
                {narrow ? [current + 1, pages.length].join(" / ") : position}
              </Text>
              <Button
                tone="secondary"
                style={{ borderRadius: 24 }}
                icon={CaretRight}
                onlyIcon
                label={t("Next slide")}
                disabled={current + 1 >= pages.length}
                onPress={() => turn(current + 1)}
              />
            </View>
          </>
        )}
      </View>
      {sections.length > 1 && (
        <View style={[styles.tight, wide && { width: 220 * scale }]}>
          <Text variant="label" muted>
            {t("Song order")}
          </Text>
          <View style={wide ? styles.tight : styles.wrap}>
            {sections.map((g, i) => {
              const first = start;
              start += g.slides.length;
              const attention = g.slides.some((s) => measureLyrics(s.text).warning);
              const active = current >= first && current < start;
              const label = g.name || t("Unlabeled lyrics");
              return (
                <Row
                  key={[label, first].join(":")}
                  label={[i + 1, label].join(". ")}
                  accessibilityHint={attention ? t("Check this section") : undefined}
                  selected={active}
                  style={{
                    gap: 7,
                    minHeight: 42,
                    paddingVertical: 6,
                    paddingHorizontal: 8,
                    maxWidth: "100%",
                  }}
                  onPress={() => turn(first)}
                >
                  <SongPosition value={i + 1} active={active} />
                  <Text variant="label" tone={active ? color.brand : color.ink}>
                    {label}
                  </Text>
                  {attention && <WarningCircle size={16} color={color.wait} />}
                </Row>
              );
            })}
          </View>
        </View>
      )}
    </View>
  );
}
