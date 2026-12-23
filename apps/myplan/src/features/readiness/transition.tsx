import { useVideoPlayer, type VideoSource, VideoView } from "expo-video";
import { useEffect, useEffectEvent, useLayoutEffect, useState } from "react";
import { Image, StyleSheet, View } from "react-native";
import { Button, Notice, styles, Text } from "@/components/controls";
import { Play } from "@/components/icons";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { privateVideo } from "@/platform/video";
import { call, endpoint } from "@/services/api/client";
import type { ClipTransition, PageChanges, PageFrame } from "@/services/api/routes";
import { useUI } from "@/stores/ui";
import { color } from "@/theme/tokens";
import { binaryUri } from "../library/preview";
import { usePlan } from "../rundowns/edit";

export function Revision({ value }: { value: PageChanges }) {
  const t = useT();
  const facts = [
    value.added && t("{{count}} new", { count: value.added }),
    value.changed && t("{{count}} changed", { count: value.changed }),
    value.removed && t("{{count}} removed", { count: value.removed }),
    value.reordered && t("Order changed"),
    value.kept && t("{{count}} unchanged", { count: value.kept }),
  ];
  return (
    <View style={styles.tight}>
      <Text variant="label">{value.file}</Text>
      <Text variant="small" muted>
        {facts.filter(Boolean).join(" · ")}
      </Text>
    </View>
  );
}

type Phase = "before" | "opening" | "ending" | "after" | "full";
type Preview = { clip: ClipTransition; full: boolean; close: (completed?: boolean) => void };

function Movie({
  clip,
  source,
  full,
  advance,
  fail,
}: Pick<Preview, "clip" | "full"> & {
  source: VideoSource;
  advance: (step: "ending" | "after") => void;
  fail: () => void;
}) {
  const player = useVideoPlayer(source, (p) => {
    p.muted = true;
    p.loop = false;
    p.staysActiveInBackground = false;
    p.audioMixingMode = "mixWithOthers";
  });
  const report = useEffectEvent(advance);
  const failed = useEffectEvent(fail);
  useLayoutEffect(() => {
    let started = false;
    let ending = false;
    let done = false;
    const start = clip.start / 1000;
    let end = 0;
    function stop() {
      if (!done && started && !full && useUI.getState().active) {
        done = true;
        player.pause();
        report("after");
      }
    }
    function ready({ status }: { status: string }) {
      if (done) return;
      if (status === "error") {
        failed();
        return;
      }
      if (full || started || status !== "readyToPlay" || !useUI.getState().active) return;
      end = clip.end == null ? player.duration : clip.end / 1000;
      if (!Number.isFinite(end) || end <= start || end > player.duration + 0.1) {
        failed();
        return;
      }
      started = true;
      player.currentTime = start;
      player.play();
    }
    const status = player.addListener("statusChange", ready);
    const ended = player.addListener("playToEnd", stop);
    const time = player.addListener("timeUpdate", ({ currentTime }) => {
      if (!started || done || full) return;
      if (currentTime >= end - 0.04) {
        stop();
        return;
      }
      if (!ending && end - start > 4.5 && currentTime >= start + 2) {
        ending = true;
        report("ending");
        player.currentTime = end - 2;
      }
    });
    if (!full) player.timeUpdateEventInterval = 0.075;
    ready({ status: player.status });
    return () => {
      done = true;
      status.remove();
      time.remove();
      ended.remove();
      player.timeUpdateEventInterval = 0;
      player.pause();
    };
  }, [player, clip.start, clip.end, full]);
  return (
    <VideoView
      style={StyleSheet.absoluteFill}
      contentFit="contain"
      nativeControls={full}
      player={player}
      playsInline
    />
  );
}

function PreviewSheet({ clip, full, close }: Preview) {
  const { booth, doc, queue, reload } = usePlan();
  const t = useT();
  const [exit, leave] = useSheetExit();
  const [phase, show] = useState<Phase>(full ? "full" : "before");
  const [source, setSource] = useState<VideoSource>();
  const [stills, setStills] = useState<{ before: string; after: string }>();
  const [loaded, mark] = useState<Phase>();
  const [error, fail] = useState("");
  const active = useUI((s) => s.active);
  const failed = () => fail(t("Preview interrupted. Check the file and try again."));
  const interrupted = useEffectEvent(failed);
  const ended = useEffectEvent(() => leave(() => close(true)));
  const stopped = useEffectEvent(() => leave(() => close(false)));
  const id = booth.id;
  const document = doc.id;
  const account = queue.account;
  useEffect(() => {
    if (!active) stopped();
  }, [active]);
  useEffect(() => {
    if (!active) return;
    const abort = new AbortController();
    const frame = async ({ version, step, n }: PageFrame) =>
      binaryUri(
        "image/jpeg",
        await call("speakerSlide", {
          path: { id, version, page: String(n) },
          query: { step: String(step) },
          signal: abort.signal,
          account,
        }),
      );
    const url = endpoint("download", { id, doc: document, item: clip.item, asset: clip.asset });
    (async () => {
      const src = await privateVideo(`${url}?version=${encodeURIComponent(clip.version)}`, account);
      if (abort.signal.aborted) return;
      if (!full) {
        const [before, after] = await Promise.all([frame(clip.before), frame(clip.after)]);
        if (abort.signal.aborted) return;
        setStills({ before, after });
      }
      setSource(src);
    })().catch((e) => {
      if (!abort.signal.aborted) fail(problem(e));
    });
    return () => abort.abort();
  }, [active, account, clip, id, document, full]);
  useEffect(() => {
    if (!active || error || full) return;
    const abort = new AbortController();
    const timer = setTimeout(
      async () => {
        if (!useUI.getState().active) return;
        if (phase === "before" && loaded === phase) {
          show("opening");
          return;
        }
        if (phase !== "after" || loaded !== phase) {
          interrupted();
          return;
        }
        // Only the end of an uninterrupted, visible preview earns evidence.
        try {
          await call("confirmTransition", {
            path: { id, doc: document },
            body: { token: clip.token },
            account,
            signal: abort.signal,
          });
          if (!abort.signal.aborted && useUI.getState().active) ended();
        } catch (e) {
          if (!abort.signal.aborted) fail(problem(e));
        }
      },
      loaded === phase ? 1200 : 16000,
    );
    return () => {
      clearTimeout(timer);
      abort.abort();
    };
  }, [account, active, clip.token, document, error, full, id, loaded, phase]);
  const slide = phase === "before" || phase === "after" ? phase : undefined;
  const label = t(
    phase === "before"
      ? "Slide before video"
      : phase === "after"
        ? "Slide after video"
        : phase === "opening"
          ? "Video opening"
          : phase === "ending"
            ? "Video ending"
            : "Full video",
  );
  return (
    <Sheet
      exitRef={exit}
      wide
      title={t("Preview")}
      dismissLabel={t("Stop preview")}
      onDismiss={() => close(false)}
    >
      {error ? (
        <Notice
          tone="fault"
          action={
            <Button
              label={t("Refresh")}
              onPress={() => {
                leave(() => close(false));
                void reload();
              }}
            />
          }
        >
          {error}
        </Notice>
      ) : (
        active && (
          <View testID="transition-player" style={styles.tight}>
            <View
              style={{
                width: "100%",
                aspectRatio: 16 / 9,
                backgroundColor: color.ink,
                borderRadius: 12,
                overflow: "hidden",
              }}
            >
              {slide && stills && (
                <Image
                  key={slide}
                  style={StyleSheet.absoluteFill}
                  resizeMode="contain"
                  source={{ uri: stills[slide] }}
                  accessibilityLabel={label}
                  onLoad={() => mark(slide)}
                  onError={failed}
                />
              )}
              {!slide && !!source && (
                <Movie source={source} full={full} clip={clip} advance={show} fail={failed} />
              )}
            </View>
            <Text testID="transition-phase" variant="label" accessibilityLiveRegion="polite">
              {source ? label : t("Loading preview…")}
            </Text>
            <Text variant="small" muted>
              {clip.name}
            </Text>
          </View>
        )
      )}
    </Sheet>
  );
}

export function Transition({ clip }: { clip: ClipTransition }) {
  const t = useT();
  const { reachable, reload } = usePlan();
  const [preview, set] = useState<"play" | "full">();
  const [seen, confirm] = useState(false);
  const checked = seen || !!clip.watched;
  const mode = t(
    clip.loop
      ? "Repeat video"
      : clip.inherit
        ? "Uses segment timing"
        : clip.auto
          ? "Continue automatically"
          : "Operator advances",
  );
  return (
    <View style={{ gap: 6, paddingVertical: 8 }}>
      <Text variant="label">{clip.name}</Text>
      <Text>
        {t("Slide {{first}} → Video → Slide {{last}}", {
          first: clip.before.slide ?? clip.before.n,
          last: clip.after.slide ?? clip.after.n,
        })}
      </Text>
      <Text variant="small" muted>
        {mode}
      </Text>
      <Text variant="small" tone={checked ? color.good : color.muted} accessibilityLiveRegion="polite">
        {t(checked ? "Opening and ending previewed" : "Silent preview")}
      </Text>
      <View style={styles.wrap}>
        <Button
          small
          icon={Play}
          label={t("Play transition")}
          disabled={!reachable}
          onPress={() => set("play")}
        />
        <Button
          small
          tone="quiet"
          label={t("Full video")}
          disabled={!reachable}
          onPress={() => set("full")}
        />
      </View>
      {!!preview && (
        <PreviewSheet
          clip={clip}
          full={preview === "full"}
          close={(done) => {
            set(undefined);
            if (done) {
              confirm(true);
              void reload();
            }
          }}
        />
      )}
    </View>
  );
}
