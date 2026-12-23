import type { ReactNode } from "react";
import { View } from "react-native";
import { color } from "@/theme/tokens";
import { Row, styles, Text } from "./controls";
import { type Books, CaretRight } from "./icons";
import type { SheetSource } from "./sheet";

// A lightweight action or disclosure in a list. The sheet's next step owns
// the filled button. A custom leading mark can replace the line icon.
export function DetailAction({
  icon: Icon,
  leading,
  label,
  hint,
  action,
  disabled,
  selected,
  direct = false,
  danger = false,
  testID,
  ref,
}: {
  icon?: typeof Books;
  leading?: ReactNode;
  label: string;
  hint?: string;
  action: () => void;
  disabled?: boolean;
  selected?: boolean;
  direct?: boolean;
  danger?: boolean;
  testID?: string;
  ref?: SheetSource;
}) {
  return (
    <Row
      ref={ref}
      label={label}
      accessibilityHint={hint}
      onPress={action}
      disabled={disabled}
      selected={selected}
      testID={testID}
    >
      {leading ??
        (Icon && (
          <View>
            <Icon size={20} color={danger ? color.danger : color.body} />
          </View>
        ))}
      <View style={styles.fill}>
        <Text variant="label" tone={danger ? color.danger : undefined}>
          {label}
        </Text>
        {!!hint && (
          <Text muted variant="small">
            {hint}
          </Text>
        )}
      </View>
      {!direct && (
        <View>
          <CaretRight size={15} color={color.muted} />
        </View>
      )}
    </Row>
  );
}
