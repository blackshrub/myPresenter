import { useQuery } from "@tanstack/react-query";
import { useLayoutEffect, useRef, useState } from "react";
import { Image, View } from "react-native";
import { useLayout } from "@/components/layout";
import type { SheetScroll } from "@/components/sheet";
import { useBooth } from "@/features/booths/workspace";
import { binaryUri } from "@/features/library/preview";
import { call } from "@/services/api/client";
import type { MaterialResult, MaterialTile, SlideTile, Speaker } from "@/services/api/routes";
import { useUI } from "@/stores/ui";
import { color } from "@/theme/tokens";

// A video picker, a reorder or selection controls can move a row without
// resizing it. Read offsets by source slide ID from the existing row refs.
export function useVisibleSlides(
  row: (id: string) => React.ComponentRef<typeof View> | undefined,
  tiles: MaterialTile[],
  resolving: boolean,
) {
  const list = useRef<React.ComponentRef<typeof View>>(null);
  const height = useRef(0);
  const offset = useRef(0);
  const [visible, setVisible] = useState(new Set<number>());
  const slides = tiles.flatMap((tile) =>
    "page" in tile && (!resolving || tile.enabled) ? [tile.index] : [],
  );

  function measure() {
    if (!list.current || !height.current) return;
    const top = offset.current - list.current.offsetTop;
    const bottom = top + height.current;
    // Find the first visible slide without measuring the entire deck.
    let lo = 0,
      hi = slides.length;
    while (lo < hi) {
      const mid = (lo + hi) >>> 1;
      const el = row(String(slides[mid]));
      if (el && el.offsetTop + el.offsetHeight <= top) lo = mid + 1;
      else hi = mid;
    }
    const next = new Set<number>();
    for (let i = lo; i < slides.length; i++) {
      const el = row(String(slides[i]));
      if (el && el.offsetTop >= bottom) break;
      if (el) next.add(slides[i]);
    }
    setVisible((prev) => (prev.size === next.size && [...prev].every((id) => next.has(id)) ? prev : next));
  }

  useLayoutEffect(() => {
    const id = requestAnimationFrame(measure);
    return () => cancelAnimationFrame(id);
  });

  return {
    visible,
    list,
    scroll: {
      scrollEventThrottle: 100,
      onContentSizeChange: measure,
      onLayout({ nativeEvent }) {
        height.current = nativeEvent.layout.height;
        measure();
      },
      onScroll({ nativeEvent }) {
        offset.current = nativeEvent.contentOffset.y;
        measure();
      },
    } satisfies SheetScroll,
  };
}

// The booth preview channel renders one frame at a time. Unmounting a
// thumbnail cancels its queued request. Moving a row keeps its cache key.
let frame = Promise.resolve();
type Props = {
  tile: SlideTile;
  view: MaterialResult;
  guest?: Speaker;
};
export function Thumbnail({ visible, ...props }: Props & { visible: boolean }) {
  const { width, scale } = useLayout();
  const active = useUI((s) => s.active);
  return (
    <View
      style={{
        width: width < 370 * scale ? 78 : width < 680 * scale ? 112 : 136,
        aspectRatio: 16 / 9,
        borderRadius: 5,
        backgroundColor: color.hover,
        overflow: "hidden",
      }}
    >
      {visible && active && <Preview {...props} />}
    </View>
  );
}

function Preview({ tile, view, guest }: Props) {
  const { booth, data } = useBooth();
  const screen = view.screens?.[0];
  const deck = view.deck;
  const revision = view.deckRevision;
  const pictures = guest?.files.filter((f) => f.after == null) ?? [];
  const version = guest?.canva?.id ?? pictures[pictures.length > 1 ? tile.page - 1 : 0]?.version;
  const resolve = !!view.resolve?.length;
  const key = resolve ? version : deck;
  const image = useQuery({
    queryKey: ["material-preview", data.draftKey, key, revision, screen?.id, tile.index, resolve],
    enabled: !!key && (resolve || !!screen) && data.confirmed,
    gcTime: 15000,
    staleTime: 60000,
    queryFn: ({ signal }) => {
      const next = frame.then(async () => {
        if (signal.aborted) throw new TypeError("inactive");
        if (resolve && version)
          return binaryUri(
            "image/jpeg",
            await call("speakerSlide", {
              path: { id: booth.id, version, page: String(pictures.length > 1 ? 1 : tile.page) },
              signal,
            }),
          );
        if (!screen || !deck) return null;
        return binaryUri(
          "image/png",
          await call("previewSlide", {
            path: { id: booth.id },
            signal,
            body: {
              screen: screen.id,
              presentation: deck,
              revision: revision ?? undefined,
              index: tile.index,
            },
          }),
        );
      });
      frame = next.then(
        () => {},
        () => {},
      );
      return next;
    },
  });
  return image.data ? (
    <Image
      source={{ uri: image.data }}
      resizeMode="contain"
      style={{
        width: "100%",
        height: "100%",
        backgroundColor: "#161719",
      }}
    />
  ) : null;
}
