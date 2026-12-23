import { useQuery } from "@tanstack/react-query";
import { type ReactNode, useState } from "react";
import { Image, ScrollView, View } from "react-native";
import { Choices } from "@/components/choices";
import { Button, Notice, styles, Text } from "@/components/controls";
import { ArrowLeft, ArrowRight, MagnifyingGlass } from "@/components/icons";
import { Sheet } from "@/components/sheet";
import { useBooth } from "@/features/booths/workspace";
import { usePlan } from "@/features/rundowns/edit";
import { canReadSlides, playbackSections } from "@/features/rundowns/model";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { usePageKeys } from "@/platform/keyboard";
import { call } from "@/services/api/client";
import type {
  Link,
  PassageSource,
  PlanDoc,
  PreviewCard,
  Screen,
  SlideRequest,
  SlideText,
} from "@/services/api/routes";
import { color } from "@/theme/tokens";

export function useSlides(id: string) {
  const { booth, data, reachable } = useBooth();
  return useQuery({
    queryKey: [
      "slides",
      data.draftKey,
      id,
      data.epoch,
      data.presentations.find((p) => p.id === id)?.revision,
      data.confirmed,
    ],
    queryFn: ({ signal }) => call("libraryPreview", { path: { id: booth.id, item: id }, signal }),
    enabled: reachable && canReadSlides(data, id),
    staleTime: 5000,
  });
}
export function binaryUri(mime: string, buffer: ArrayBuffer) {
  const bytes = new Uint8Array(buffer);
  if ("toBase64" in bytes && typeof bytes.toBase64 === "function") {
    return `data:${mime};base64,${bytes.toBase64()}`;
  }
  let result = "";
  for (let i = 0; i < bytes.length; i += 8192) result += String.fromCharCode(...bytes.subarray(i, i + 8192));
  return `data:${mime};base64,${btoa(result)}`;
}
export function previewCard(doc: PlanDoc, itemId: string, presentation: string): PreviewCard | undefined {
  const saved = doc.segments.some((s) =>
    s.items?.some((i) => i.id === itemId && i.presentation?.presentationId === presentation),
  );
  if (saved) return { documentId: doc.id, itemId, revision: doc.revision };
}

// All previews use the same off-air render. The booth resolves media and display
// settings from the saved card, without sending local file paths to the phone.
export function useSlideFrame(target: Screen | undefined, request: Omit<SlideRequest, "screen"> | undefined) {
  const { data, booth, reachable } = useBooth();
  return useQuery({
    queryKey: ["preview", data.draftKey, data.epoch, target?.id, target?.width, target?.height, request],
    enabled: !!target && !!request && data.confirmed && reachable,
    retry: false,
    gcTime: 20000,
    staleTime: 15000,
    queryFn: async ({ signal }) => {
      // Skip slides passed through while the PIC steps quickly through a song.
      await new Promise((resolve) => setTimeout(resolve, 150));
      if (signal.aborted || !target || !request) throw new Error("Preview canceled");
      let warnings = "";
      const frame = await call("previewSlide", {
        signal,
        path: { id: booth.id },
        body: { ...request, screen: target.id },
        timeout: 12000,
        onHeaders: (headers) => {
          warnings = headers.get("X-Slide-Warnings") ?? "";
        },
      });
      if (signal.aborted) throw new Error("Preview canceled");
      return { uri: binaryUri("image/png", frame), warnings };
    },
  });
}

type Source = { presentation: string; revision: string; card?: PreviewCard } | { passage: PassageSource };
export function Slides({
  slides,
  screens,
  source,
  reload,
}: {
  slides: SlideText[];
  screens: Screen[];
  source: Source;
  reload?: () => void;
}) {
  const t = useT();
  const [screen, select] = useState("");
  const [at, set] = useState(0);
  const [zoom, expand] = useState(false);
  const current = Math.min(at, slides.length - 1);
  const slide = slides[current];
  const keys = usePageKeys((by) => {
    if (slides[current + by]) set(current + by);
  });
  const target = screens.find((s) => s.id === screen) ?? screens[0];
  const index = slide?.index ?? current;
  const image = useSlideFrame(target, slide ? { ...source, index } : undefined);
  if (!slide) return <Notice>{t("There are no slides to show.")}</Notice>;
  const first = slides.findIndex((s) => s.page === slide.page);
  const step = slide.page && slides.filter((s) => s.page === slide.page).length > 1 ? current - first + 1 : 0;
  const caption = slide.page
    ? t("Slide {{page}}", { page: slide.page }) + (step ? ` · ${t("Step {{step}}", { step })}` : "")
    : t("Slide {{page}} of {{count}}", { page: current + 1, count: slides.length });
  const alt = [caption, slide.section, slide.text].filter(Boolean).join(" · ");
  const aspectRatio = target?.width && target.height ? target.width / target.height : 16 / 9;
  const content = image.data ? (
    <Image
      resizeMode="contain"
      accessibilityLabel={alt}
      source={{ uri: image.data.uri }}
      style={{ width: zoom ? Math.max(860, target.width) : "100%", aspectRatio, backgroundColor: color.ink }}
    />
  ) : null;
  const controls = slides.length > 1 && (
    <View {...keys} style={styles.between}>
      <Button
        onlyIcon
        icon={ArrowLeft}
        label={t("Previous slide")}
        small
        onPress={() => set(current - 1)}
        disabled={current <= 0}
      />
      <Text accessibilityLiveRegion="polite" variant="label">
        {caption}
      </Text>
      <Button
        onlyIcon
        icon={ArrowRight}
        label={t("Next slide")}
        small
        onPress={() => set(current + 1)}
        disabled={current + 1 >= slides.length}
      />
    </View>
  );
  return (
    <View style={styles.tight}>
      {screens.length > 1 ? (
        <Choices
          label={t("Preview screen")}
          options={screens.map((s) => ({ id: s.id, label: s.name }))}
          value={target.id}
          onChange={select}
        />
      ) : (
        target && (
          <Text variant="small" muted>
            {target.name} · {target.width} × {target.height}
          </Text>
        )
      )}
      {image.isError ? (
        <Notice
          tone="fault"
          action={
            <Button
              label={t("Refresh preview")}
              onPress={() => {
                reload?.();
                void image.refetch();
              }}
            />
          }
        >
          {problem(image.error)}
        </Notice>
      ) : image.isFetching && !content ? (
        <View style={[styles.center, { flex: undefined, aspectRatio, backgroundColor: color.panel }]}>
          <Text muted>{t("Preparing slide…")}</Text>
        </View>
      ) : (
        !zoom && content
      )}
      {controls}
      {!!slide.text && <Text selectable>{slide.text}</Text>}
      {image.data && (
        <>
          <Button
            label={t("Enlarge preview")}
            icon={MagnifyingGlass}
            small
            tone="quiet"
            onPress={() => expand(true)}
          />
          {image.data.warnings.includes("textTooLarge") && (
            <Notice tone="wait">{t("Check the text size. Some text can extend past the screen.")}</Notice>
          )}
          {image.data.warnings.includes("missingFonts") && (
            <Notice tone="wait">
              {t("myPresenter used a substitute font. Ask the operator to check the slide.")}
            </Notice>
          )}
          {image.data.warnings.includes("mediaMissing") && (
            <Notice tone="wait">
              {t("Media missing at the booth. Ask the operator to check the file.")}
            </Notice>
          )}
        </>
      )}
      {zoom && (
        <Sheet title={caption} wide onDismiss={() => expand(false)}>
          {controls}
          <ScrollView horizontal>{content}</ScrollView>
        </Sheet>
      )}
    </View>
  );
}
export function SlidePlaceholder() {
  const t = useT();
  return (
    <View
      accessible
      accessibilityLabel={t("Loading slides…")}
      accessibilityState={{ busy: true }}
      style={{
        aspectRatio: 16 / 9,
        justifyContent: "center",
        padding: "8%",
        gap: 10,
        borderRadius: 10,
        backgroundColor: color.panel,
      }}
    >
      <View style={{ height: 14, width: "62%", borderRadius: 6, backgroundColor: color.line }} />
      <View style={{ height: 9, width: "82%", borderRadius: 5, backgroundColor: color.line }} />
      <View style={{ height: 9, width: "44%", borderRadius: 5, backgroundColor: color.line }} />
    </View>
  );
}
export function Preview({
  item,
  link,
  context,
  fallback,
}: {
  item: string;
  link?: Link;
  context?: { doc: PlanDoc; itemId: string };
  fallback?: ReactNode;
}) {
  const { data } = useBooth();
  const card =
    context && data.features.includes("cardPreview")
      ? previewCard(context.doc, context.itemId, item)
      : undefined;
  const t = useT();
  const result = useSlides(item);
  const doc = result.data;
  if (fallback && (!doc || result.isError)) return fallback;
  if (!result.isEnabled && !doc) return <Text muted>{t("Preview unavailable")}</Text>;
  if (result.isError)
    return (
      <Notice tone="fault" action={<Button label={t("Try again")} onPress={() => void result.refetch()} />}>
        {problem(result.error)}
      </Notice>
    );
  if (!doc) return <SlidePlaceholder />;
  return (
    <Slides
      key={doc.revision}
      screens={link?.slideRange?.verses?.length && !card ? [] : doc.screens}
      slides={playbackSections(doc, link).flatMap((g) => g.slides)}
      source={{ presentation: item, revision: doc.revision, card }}
      reload={() => void result.refetch()}
    />
  );
}
export function CardPreview() {
  const { active, show, title, confirmed } = usePlan();
  const link = active?.presentation;
  const t = useT();
  return (
    <Sheet title={title} context={t("Preview")} wide onDismiss={() => show("")}>
      {active && !!link?.presentationId && (
        <Preview item={link.presentationId} link={link} context={{ doc: confirmed, itemId: active.id }} />
      )}
    </Sheet>
  );
}
