import { useRef, useState } from "react";
import { View } from "react-native";
import { Row, styles, Text } from "@/components/controls";
import { CaretRight, Check, MicrophoneStage } from "@/components/icons";
import { Sheet, type SheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { focusAction } from "@/platform/focus";
import type { Language } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { languageNames, languages } from "./lyric-lines";

export function LanguagePicker({
  title,
  options,
  value,
  close,
  select,
}: {
  title: string;
  options: Language[];
  value?: Language;
  close: () => void;
  select: (code: Language) => void;
}) {
  const exit = useRef<SheetExit>(null);
  return (
    <Sheet title={title} onDismiss={close} exitRef={exit}>
      <LanguageOptions
        value={value}
        options={options}
        select={(code) => exit.current?.(() => select(code))}
      />
    </Sheet>
  );
}

export function LanguageOptions({
  options,
  value,
  select,
}: {
  options: Language[];
  value?: Language;
  select: (code: Language) => void;
}) {
  const t = useT();
  return (
    <View style={{ gap: 2 }}>
      {options.map((code) => {
        const name = t(languageNames[code]);
        const active = value === code;
        return (
          <Row
            key={code}
            label={name}
            selected={value ? active : undefined}
            onPress={() => select(code)}
            style={{ minHeight: 50 }}
          >
            <Text style={styles.fill} variant="item" tone={active ? color.brand : color.ink}>
              {name}
            </Text>
            {active && <Check size={20} weight="bold" color={color.brand} />}
          </Row>
        );
      })}
    </View>
  );
}

export function SungLanguage({
  value,
  change,
  testID = "sung-language",
}: {
  value: Language;
  change?: (code: Language) => void;
  testID?: string;
}) {
  const [open, setOpen] = useState(false);
  const t = useT();
  const title = t("Sung language");
  const current = t(languageNames[value]);
  const content = (
    <>
      <MicrophoneStage size={20} color={color.body} />
      <View style={[styles.fill, styles.wrap, { justifyContent: "space-between", rowGap: 1 }]}>
        <Text variant="label">{title}</Text>
        <Text variant="label" tone={color.brand}>
          {current}
        </Text>
      </View>
    </>
  );
  if (!change) return <View style={[styles.row, { paddingHorizontal: 10 }]}>{content}</View>;
  function close() {
    setOpen(false);
    focusAction(testID, true);
  }
  return (
    <>
      <Row
        testID={testID}
        label={[title, current].join(" · ")}
        accessibilityState={{ expanded: open }}
        onPress={() => setOpen(true)}
      >
        {content}
        <CaretRight size={15} color={color.muted} />
      </Row>
      {open && (
        <LanguagePicker
          title={title}
          options={languages}
          value={value}
          close={close}
          select={(code) => {
            change(code);
            close();
          }}
        />
      )}
    </>
  );
}
