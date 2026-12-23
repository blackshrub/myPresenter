import { useEvent } from "expo";
import { useVideoPlayer, type VideoSource, VideoView } from "expo-video";
import { useEffect, useState } from "react";
import { Image, StyleSheet, View } from "react-native";
import { Button, styles, Text } from "@/components/controls";
import { ArrowLeft, ArrowRight, FileVideo } from "@/components/icons";
import { useT } from "@/i18n";
import { privateMedia, privateVideo } from "@/platform/video";
import { endpoint } from "@/services/api/client";
import type { Item, SpeakerOrder } from "@/services/api/routes";
import { color, radius } from "@/theme/tokens";
import { Preview } from "../library/preview";
import { usePlan } from "./edit";
import { canReadSlides, locked, missingMaterial } from "./model";

const frame = StyleSheet.create({
  screen: {
    aspectRatio: 16 / 9,
    width: "100%",
    backgroundColor: color.ink,
    borderRadius: radius.field,
    overflow: "hidden",
  },
});

function Movie({ source, fail }: { source: VideoSource; fail: () => void }) {
  const player = useVideoPlayer(source, (p) => {
    p.muted = true;
  });
  const { status } = useEvent(player, "statusChange", { status: player.status });
  useEffect(() => {
    if (status === "error") fail();
  }, [status, fail]);
  return <VideoView style={frame.screen} player={player} nativeControls playsInline contentFit="contain" />;
}

// Remount for every account, version and slide. Keep player credentials out
// of the query cache and never let a late request replace the current frame.
function Asset({ url, title, video }: { url: string; title: string; video: boolean }) {
  const { queue } = usePlan();
  const t = useT();
  const [source, set] = useState<Awaited<ReturnType<typeof privateMedia>>>();
  const [movie, play] = useState<VideoSource>(null);
  const [failed, fail] = useState(false);
  useEffect(() => {
    if (failed) return;
    let current = true;
    async function load() {
      try {
        if (video) {
          const result = await privateVideo(url, queue.account);
          if (current) play(result);
        } else {
          const result = await privateMedia(url, queue.account);
          if (current) set(result);
        }
      } catch {
        if (current) fail(true);
      }
    }
    void load();
    return () => {
      current = false;
    };
  }, [url, queue.account, video, failed]);
  if (failed)
    return (
      <View style={styles.tight}>
        <Text muted>{t("Preview unavailable. Open Files to check this material.")}</Text>
        <Button
          label={t("Try again")}
          onPress={() => {
            set(undefined);
            play(null);
            fail(false);
          }}
        />
      </View>
    );
  if (movie) return <Movie source={movie} fail={() => fail(true)} />;
  if (source)
    return (
      <Image
        accessibilityLabel={title}
        style={frame.screen}
        resizeMode="contain"
        source={source}
        onError={() => fail(true)}
      />
    );
  return <Text muted>{t("Loading preview…")}</Text>;
}

function SpeakerSlides({
  frames,
  title,
  playing,
}: {
  frames: SpeakerOrder[];
  title: string;
  playing: boolean;
}) {
  const t = useT();
  const { booth, queue } = usePlan();
  const [at, go] = useState(0);
  const index = Math.min(at, frames.length - 1);
  const slide = frames[index];
  if (!slide?.version || !slide.n) return null;
  const url =
    endpoint("speakerSlide", { id: booth.id, version: slide.version, page: String(slide.n) }) +
    (slide.step ? `?step=${slide.step}` : "");
  return (
    <View style={styles.tight}>
      <Asset key={queue.account + url} url={url} title={title} video={false} />
      {frames.length > 1 && !playing && (
        <View style={styles.between}>
          <Button
            label={t("Previous slide")}
            icon={ArrowLeft}
            onlyIcon
            disabled={!index}
            onPress={() => go(index - 1)}
          />
          <Text variant="label" accessibilityLiveRegion="polite">
            {t("Slide {{page}}", { page: slide.n })}
            {slide.step && slide.step > 1 ? ` · ${t("Step {{step}}", { step: slide.step })}` : ""}
            {" · "}
            {index + 1} / {frames.length}
          </Text>
          <Button
            label={t("Next slide")}
            icon={ArrowRight}
            onlyIcon
            disabled={index === frames.length - 1}
            onPress={() => go(index + 1)}
          />
        </View>
      )}
    </View>
  );
}

export function ServiceMaterial({ item, title, playing }: { item: Item; title: string; playing: boolean }) {
  const { doc, confirmed, booth, queue, data, reachable } = usePlan();
  const t = useT();
  const text =
    item.stageNote || (!item.presentation && !item.media ? item.liturgyText || item.cue : undefined);
  if (text) return text !== title ? <Text selectable>{text}</Text> : null;
  const guest = data.speakers?.find(
    (s) =>
      s.document === doc.id && s.assigned && (s.item === item.id || s.order?.some((p) => p.card === item.id)),
  );
  const parts = guest?.order?.filter((p) => p.card === item.id && p.version) ?? [];
  if (item.media) {
    const document = locked(item) ? doc.templateId : doc.id;
    const placed = parts.find((p) => p.video)?.version;
    // A lone attachment may be a reference or an unselected revision.
    const file = data.attachments?.find(
      (f) =>
        f.document === document &&
        (f.usedBy === item.id ||
          item.id === `myplan-${f.id}-${f.version}` ||
          (placed && f.version === placed)),
    );
    const video = file?.mime === "video/mp4";
    if (!file || !(video || file.mime.startsWith("image/")))
      return <Text muted>{t("Media at the booth")}</Text>;
    if (video && playing)
      return (
        <View style={styles.row}>
          <FileVideo size={20} />
          <Text style={styles.fill}>{file.name}</Text>
        </View>
      );
    const url =
      endpoint("download", { id: booth.id, doc: file.document, item: file.item, asset: file.id }) +
      "?version=" +
      encodeURIComponent(file.version);
    return <Asset key={queue.account + url} title={title} url={url} video={video} />;
  }
  const frames = parts.filter((p) => p.n && !p.video);
  const fallback = frames.length ? <SpeakerSlides frames={frames} title={title} playing={playing} /> : null;
  const id = item.presentation?.presentationId;
  if (id && reachable && canReadSlides(data, id) && !(playing && fallback))
    return (
      <Preview
        item={id}
        link={item.presentation}
        context={{ doc: confirmed, itemId: item.id }}
        fallback={fallback}
      />
    );
  if (fallback) return fallback;
  if (id) return <Text muted>{t("Connect the booth to preview these slides.")}</Text>;
  if (missingMaterial(item)) return <Text muted>{t("Waiting for material")}</Text>;
  return null;
}
