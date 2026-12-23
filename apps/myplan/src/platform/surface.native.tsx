import { TrueSheet } from "@lodev09/react-native-true-sheet";
import {
  type ReactElement,
  type ReactNode,
  type Ref,
  useImperativeHandle,
  useLayoutEffect,
  useRef,
  useState,
} from "react";
import { Platform, type ScrollView, View } from "react-native";
import { GestureHandlerRootView } from "react-native-gesture-handler";
import Animated, { useAnimatedRef } from "react-native-reanimated";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { styles } from "@/components/controls";
import { SheetViewport } from "@/components/layout";
import { Reveal } from "@/components/motion";
import type { SheetExit, SheetScroll, SheetSource } from "@/components/sheet";
import { outsideFieldTaps } from "@/platform/focus";
import { useDisplay } from "@/theme/display";
import { color } from "@/theme/tokens";

// Android's 16 dp default puts the handle on the first line of a two-line
// header. Keep the native iOS grabber and the existing space for card content.
const grabberOptions = Platform.select({ android: { topMargin: 8 } });

// Fabric can reuse the native controller in the same commit that removed
// its old content. Wait for outstanding dismissals before attaching a new
// tree. A nested sheet with its parent still open has nothing to wait for.
const dismissals = new Set<Promise<void>>();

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
  locked = false,
}: {
  exitRef?: Ref<SheetExit>;
  title: string;
  expanded?: boolean;
  header: (close: () => void) => ReactElement;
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
  const [ready, setReady] = useState(false);
  const scroll = useAnimatedRef<ScrollView>();
  const { bottom } = useSafeAreaInsets();
  const [footerHeight, measureFooter] = useState(0);
  const { reduced } = useDisplay();
  const sheet = useRef<TrueSheet>(null);
  const dismissed = useRef(false);
  const closing = useRef(false);
  const completion = useRef<(() => void) | undefined>(undefined);
  function close() {
    if (locked || closing.current || dismissed.current) return;
    if (onBack) return onBack();
    exit(onDismiss);
  }
  function finish() {
    if (dismissed.current) return;
    dismissed.current = true;
    (completion.current ?? onDismiss)();
  }
  function exit(after: () => void) {
    if (dismissed.current) return after();
    if (closing.current) return;
    const host = sheet.current;
    if (!host) return after();
    closing.current = true;
    completion.current = after;
    // A dismissal before native presentation completes can cancel the
    // presentation without a didDismiss event. Both paths settle only once.
    void host.dismiss(!reduced).then(finish, finish);
  }
  useImperativeHandle(exitRef, () => exit);
  useLayoutEffect(() => {
    if (!dismissals.size) {
      setReady(true);
      return;
    }
    let active = true;
    void Promise.all(dismissals).then(() => {
      if (active) setReady(true);
    });
    return () => {
      active = false;
    };
  }, []);
  useLayoutEffect(() => {
    if (!ready) return;
    const host = sheet.current;
    dismissed.current = false;
    return () => {
      if (!host || dismissed.current) return;
      dismissed.current = true;
      const done = host.dismiss(false).catch(() => {});
      dismissals.add(done);
      void done.then(() => dismissals.delete(done));
    };
  }, [ready]);
  const last = useRef(step);
  useLayoutEffect(() => {
    if (last.current !== step) scroll.current?.scrollTo({ y: 0, animated: false });
    last.current = step;
  }, [step, scroll]);
  if (!ready) return null;
  return (
    <TrueSheet
      {...outsideFieldTaps}
      ref={sheet}
      // Constrain the scroll viewport to the space *below* the pinned header.
      style={styles.fill}
      backgroundColor="#ffffff"
      accessibilityLabel={title}
      accessibilityViewIsModal
      initialDetentIndex={0}
      initialDetentAnimated={!reduced}
      // Keep a multi-step editor stationary as its content and actions change.
      detents={expanded ? [0.94] : ["auto", 0.94]}
      grabber
      grabberOptions={grabberOptions}
      dismissible={!locked && !onBack}
      onDismissAttempt={locked ? undefined : onBack}
      onDidDismiss={finish}
      cornerRadius={22}
      scrollableRef={scroll}
      transitionRef={reduced ? undefined : source}
      header={header(close)}
      scrollableOptions={{ keyboardScrollOffset: 12 }}
      footer={footer && <View onLayout={(e) => measureFooter(e.nativeEvent.layout.height)}>{footer}</View>}
      // The native footer also owns the bottom safe area, below its React child.
      footerStyle={{ backgroundColor: color.page }}
      footerOptions={{ position: "absolute" }}
    >
      <GestureHandlerRootView {...outsideFieldTaps} style={styles.fill} unstable_forceActive>
        <Animated.ScrollView
          ref={scroll}
          {...scrollProps}
          scrollEnabled={!overlay}
          pointerEvents={overlay ? "none" : "auto"}
          aria-hidden={!!overlay}
          importantForAccessibility={overlay ? "no-hide-descendants" : "auto"}
          keyboardShouldPersistTaps="handled"
          contentContainerStyle={[styles.stack, { paddingHorizontal: 20, paddingBottom: footer ? 14 : 28 }]}
        >
          <SheetViewport.Provider value={{ scroll, bottom: footer ? footerHeight + bottom : 0 }}>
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
        </Animated.ScrollView>
        {overlay}
      </GestureHandlerRootView>
    </TrueSheet>
  );
}
