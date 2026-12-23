import {
  createContext,
  type ReactNode,
  type Ref,
  type RefObject,
  useCallback,
  useContext,
  useId,
  useRef,
} from "react";
import { type ScrollViewProps, View } from "react-native";
import { useT } from "@/i18n";
import { Surface } from "@/platform/surface";
import { useHold } from "@/stores/ui";
import { color } from "@/theme/tokens";
import { Button, styles, Text } from "./controls";
import { X } from "./icons";
import { useLayout } from "./layout";

// A button can finish a sheet with a different result from swiping it
// away. Keep the content mounted until the platform completes the exit.
export type SheetExit = (after: () => void) => void;
// Only the root sheet of a route drives navigation. Nested sheets finish
// independently, preserving the route and its scroll position.
export const SheetRoute = createContext<RefObject<SheetExit | null> | null>(null);
export function useSheetExit() {
  const ref = useRef<SheetExit>(null);
  const leave = useCallback((after: () => void) => {
    if (ref.current) ref.current(after);
    else after();
  }, []);
  return [ref, leave] as const;
}
export type SheetScroll = Pick<
  ScrollViewProps,
  "onContentSizeChange" | "onLayout" | "onScroll" | "scrollEventThrottle"
>;
export type SheetSource = RefObject<React.ComponentRef<typeof View> | null>;
export function Sheet({
  exitRef,
  title,
  expanded,
  heading,
  onDismiss,
  onBack,
  scrollProps,
  children,
  wide,
  locked,
  action,
  source,
  context,
  titleInBody,
  overlay,
  footer,
  step,
  dismissLabel,
  status,
}: {
  exitRef?: Ref<SheetExit>;
  title: string;
  expanded?: boolean;
  heading?: ReactNode;
  children: ReactNode;
  onDismiss: () => void;
  onBack?: () => void;
  scrollProps?: SheetScroll;
  wide?: boolean;
  locked?: boolean;
  action?: ReactNode;
  source?: SheetSource;
  status?: ReactNode;
  context?: string;
  titleInBody?: boolean;
  overlay?: ReactNode;
  footer?: ReactNode;
  step?: string;
  dismissLabel?: string;
}) {
  const t = useT();
  const route = useContext(SheetRoute);
  useHold(true);
  const id = useId();
  const { width, scale } = useLayout();
  const compact = width < 380 * scale;
  const room = (Math.min(width, wide ? 880 : 496) - (action ? 180 : 96)) / scale;
  const moveTitle = context && (title.includes("\n") || title.length * 11 > room);
  const header = (close: () => void) => (
    <View style={[styles.row, { paddingLeft: 20, paddingRight: 12, paddingTop: 13, paddingBottom: 10 }]}>
      <View style={styles.fill}>
        {heading ?? (
          <Text
            nativeID={id}
            variant={compact ? "subheading" : "heading"}
            accessibilityRole="header"
            accessibilityLabel={moveTitle ? context : title}
          >
            {moveTitle ? context : title}
          </Text>
        )}
        {status}
      </View>
      {action}
      <Button
        icon={dismissLabel ? undefined : X}
        onlyIcon={!dismissLabel}
        small={!!dismissLabel}
        label={dismissLabel ?? t("Close")}
        tone="quiet"
        disabled={locked}
        onPress={close}
      />
    </View>
  );
  return (
    <SheetRoute.Provider value={null}>
      <Surface
        exitRef={exitRef ?? route}
        expanded={expanded}
        scrollProps={scrollProps}
        source={source}
        title={title}
        overlay={overlay}
        header={header}
        step={step}
        footer={
          footer ? (
            <View
              testID="sheet-footer"
              style={{
                paddingHorizontal: 20,
                paddingTop: 10,
                paddingBottom: 14,
                backgroundColor: color.page,
                borderTopColor: color.line,
                borderTopWidth: 1,
              }}
            >
              {footer}
            </View>
          ) : undefined
        }
        onDismiss={onDismiss}
        onBack={onBack}
        wide={wide}
        locked={locked}
      >
        {moveTitle && !titleInBody && (
          <Text variant="subheading" selectable>
            {title}
          </Text>
        )}
        {children}
      </Surface>
    </SheetRoute.Provider>
  );
}
export function Confirm({
  exitRef,
  title,
  action,
  children,
  onCancel,
  onConfirm,
  busy,
  danger = true,
}: {
  exitRef?: RefObject<SheetExit | null>;
  title: string;
  action: string;
  children: ReactNode;
  onCancel: () => void;
  onConfirm: () => void;
  busy?: boolean;
  danger?: boolean;
}) {
  const t = useT();
  const local = useRef<SheetExit>(null);
  const route = useContext(SheetRoute);
  const ref = exitRef ?? route ?? local;
  return (
    <Sheet exitRef={ref} title={title} onDismiss={onCancel} locked={busy}>
      <Text>{children}</Text>
      <View style={[styles.wrap, { justifyContent: "flex-end" }]}>
        <Button label={t("Cancel")} onPress={() => ref.current?.(onCancel)} disabled={busy} />
        <Button tone={danger ? "danger" : "primary"} label={action} busy={busy} onPress={onConfirm} />
      </View>
    </Sheet>
  );
}
