import { type ReactNode, type Ref, useImperativeHandle, useLayoutEffect, useRef } from "react";
import { createPortal, flushSync } from "react-dom";
import { ScrollView, View } from "react-native";
import { useAnimatedRef } from "react-native-reanimated";
import { styles } from "@/components/controls";
import { SheetViewport, useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import type { SheetExit, SheetScroll, SheetSource } from "@/components/sheet";
import { useDisplay } from "@/theme/display";
import { motion } from "@/theme/tokens";

export function Surface({
  exitRef,
  title,
  expanded,
  header,
  step,
  overlay,
  footer,
  source,
  children,
  onDismiss,
  onBack,
  scrollProps,
  wide = false,
  locked = false,
}: {
  exitRef?: Ref<SheetExit>;
  title: string;
  expanded?: boolean;
  header: (close: () => void) => ReactNode;
  source?: SheetSource;
  step?: string;
  overlay?: ReactNode;
  footer?: React.ReactElement;
  children: ReactNode;
  onDismiss: () => void;
  onBack?: () => void;
  scrollProps?: SheetScroll;
  wide?: boolean;
  locked?: boolean;
}) {
  const scroll = useAnimatedRef<ScrollView>();
  const modal = useRef<HTMLDialogElement>(null);
  const { compact, height, width } = useLayout();
  const { reduced } = useDisplay();
  const flight = useRef<Animation | null>(null);
  const closing = useRef(false);
  const finished = useRef(false);
  function close() {
    if (locked || closing.current) return;
    if (onBack) return onBack();
    exit(onDismiss);
  }
  function exit(after: () => void) {
    const node = modal.current;
    if (finished.current) return after();
    if (!node?.open || closing.current) return;
    closing.current = true;
    const animation = flight.current;
    if (!animation || reduced) {
      finished.current = true;
      after();
      return;
    }
    node.dataset.leaving = "true";
    animation.effect?.updateTiming({ fill: "both" });
    animation.updatePlaybackRate(-1.6);
    animation.play();
    void animation.finished.then(
      () => {
        if (modal.current !== node || !node.open || finished.current) return;
        finished.current = true;
        // Commit the destination before its focus callback runs on the next frame.
        flushSync(after);
      },
      () => {},
    );
  }
  useImperativeHandle(exitRef, () => exit);
  useLayoutEffect(() => {
    if (reduced && flight.current) flight.current.finish();
  }, [reduced]);
  useLayoutEffect(() => {
    const node = modal.current;
    if (!node) return;
    const prior = document.activeElement;
    node.showModal();
    const anchor = source?.current?.getBoundingClientRect();
    const frame = node.getBoundingClientRect();
    if (!matchMedia("(prefers-reduced-motion: reduce)").matches && node.animate) {
      const from = anchor?.height
        ? {
            transform: `translate(${anchor.x + anchor.width / 2 - frame.x - frame.width / 2}px,${anchor.y + anchor.height / 2 - frame.y - frame.height / 2}px) scale(${Math.min(1, Math.max(0.45, anchor.width / frame.width))})`,
            clipPath: `inset(${Math.min(44, Math.max(0, 50 - (50 * anchor.height) / frame.height))}% 0 round 20px)`,
          }
        : {
            transform: node.classList.contains("phone") ? "translateY(48px)" : "translateY(6px) scale(.98)",
            clipPath: "inset(0% 0 round 18px)",
          };
      flight.current = node.animate(
        [
          { ...from, opacity: 0 },
          // Solid early, so the sheet never shows its text over the list behind it.
          { opacity: 1, offset: 0.3 },
          { transform: "none", opacity: 1, clipPath: "inset(0% 0 round 18px)" },
        ],
        { duration: anchor?.height ? motion.travel : motion.reveal, easing: "cubic-bezier(.22,.72,.22,1)" },
      );
    }
    // Changing from card details to files can remove several hundred
    // pixels in one frame. Measure the intrinsic content, not the animated
    // dialog, so the bottom edge stays anchored throughout the change. On a
    // wide screen the centred dialog would jump instead: both edges glide.
    let previous = frame.height;
    let viewport = window.innerHeight;
    let resize: Animation | undefined;
    const content = node.firstElementChild;
    const observer =
      typeof ResizeObserver === "undefined"
        ? null
        : new ResizeObserver(([entry]) => {
            const height = entry.contentRect.height;
            const start = resize?.playState === "running" ? node.offsetHeight : previous;
            const sameViewport = viewport === window.innerHeight;
            previous = height;
            viewport = window.innerHeight;
            resize?.cancel();
            if (
              !sameViewport ||
              !height ||
              Math.abs(start - height) < 8 ||
              closing.current ||
              !node.animate ||
              matchMedia("(prefers-reduced-motion: reduce)").matches
            )
              return;
            resize = node.animate([{ height: `${start}px` }, { height: `${height}px` }], {
              duration: motion.reveal,
              easing: "cubic-bezier(.22,.72,.22,1)",
            });
          });
    if (content) observer?.observe(content);
    // A field that only filters the list below it would cover that list with the keyboard of a phone.
    const first = node.querySelector<HTMLElement>(
      'input:not([disabled],[aria-hidden="true"],[type="search"]),textarea:not([disabled])',
    );
    // Do not focus a field hidden behind the pinned footer at large text sizes.
    const bottom = first?.getBoundingClientRect().bottom ?? 0;
    const edge = node.querySelector('[data-testid="sheet-footer"]')?.getBoundingClientRect().top;
    const visible = bottom <= (edge ?? frame.bottom);
    (first && visible ? first : node).focus({ preventScroll: true });
    return () => {
      observer?.disconnect();
      resize?.cancel();
      flight.current?.cancel();
      flight.current = null;
      node.close();
      requestAnimationFrame(() => {
        if (document.activeElement !== document.body && document.activeElement !== node) return;
        const dialogs = document.querySelectorAll<HTMLDialogElement>("dialog[open]");
        const top = dialogs.item(dialogs.length - 1);
        if (top && !top.contains(prior)) {
          // Assigning a file removes the original “Use” button.
          (top.querySelector<HTMLElement>('[data-testid="assignment-return"]') ?? top).focus({
            preventScroll: true,
          });
          return;
        }
        const fallback =
          document.querySelector<HTMLElement>('[data-testid="chosen-card"]') ??
          document.querySelector<HTMLElement>('[data-testid="return-focus"],[data-testid="new-document"]');
        const target =
          prior instanceof HTMLElement && prior.isConnected && prior !== document.body ? prior : fallback;
        target?.focus({ preventScroll: true });
      });
    };
  }, [source]);
  const last = useRef(step);
  useLayoutEffect(() => {
    const node = modal.current;
    if (!node || last.current === step) return;
    last.current = step;
    const input = node.querySelector<HTMLElement>(
      'input:not([disabled],[aria-hidden="true"]),textarea:not([disabled])',
    );
    (input ?? node).focus({ preventScroll: true });
  }, [step]);
  if (typeof document === "undefined") return null;
  return createPortal(
    <dialog
      ref={modal}
      tabIndex={-1}
      aria-label={title}
      data-expanded={expanded || undefined}
      className={compact ? "phone" : undefined}
      style={{ maxHeight: "94dvh", width: compact ? "100%" : Math.min(width - 48, wide ? 880 : 496) }}
      onClickCapture={(e) => {
        if (closing.current) {
          e.preventDefault();
          e.stopPropagation();
        }
      }}
      onKeyDownCapture={(e) => {
        if (closing.current) {
          e.preventDefault();
          e.stopPropagation();
        }
      }}
      onCancel={(e) => {
        if (e.target !== e.currentTarget) return;
        e.preventDefault();
        close();
      }}
      onPointerDown={(e) => {
        if (e.target === e.currentTarget) close();
      }}
    >
      <View style={{ maxHeight: height * 0.93, height: expanded ? Math.min(900, height * 0.93) : undefined }}>
        {header(close)}
        <ScrollView
          key={step}
          ref={scroll}
          {...scrollProps}
          scrollEnabled={!overlay}
          pointerEvents={overlay ? "none" : "auto"}
          aria-hidden={!!overlay}
          importantForAccessibility={overlay ? "no-hide-descendants" : "auto"}
          {...(overlay ? { inert: true } : {})}
          keyboardShouldPersistTaps="handled"
          style={expanded ? styles.fill : { flexShrink: 1 }}
          contentContainerStyle={[styles.stack, { paddingHorizontal: 20, paddingBottom: footer ? 14 : 24 }]}
        >
          <SheetViewport.Provider value={{ scroll, bottom: 0 }}>
            {step ? (
              <Reveal
                key={step}
                horizontal
                distance={10}
                fromOpacity={0.58}
                duration={150}
                style={styles.stack}
              >
                {children}
              </Reveal>
            ) : (
              children
            )}
          </SheetViewport.Provider>
        </ScrollView>
        {overlay}
        {footer}
      </View>
    </dialog>,
    document.body,
  );
}
