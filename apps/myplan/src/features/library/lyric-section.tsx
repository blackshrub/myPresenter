import { useState } from "react";
import { View } from "react-native";
import { Button, Field, Row, styles, Text } from "@/components/controls";
import { PencilSimple, Plus } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import type { SongGroup } from "@/services/api/routes";
import { color, radius } from "@/theme/tokens";
import { nextSectionName } from "./lyric-pages";

export function NewSection({
  groups,
  close,
  add,
}: {
  groups: SongGroup[];
  close: () => void;
  add: (name: string) => void;
}) {
  const t = useT();
  const { width, scale } = useLayout();
  const [ref, leave] = useSheetExit();
  const [custom, name] = useState<string>();
  const label = custom?.trim();
  const taken = !!label && groups.some((g) => g.name.trim().toLowerCase() === label.toLowerCase());
  function submit(value?: string) {
    if (value) leave(() => add(value));
  }
  return (
    <Sheet exitRef={ref} title={t("New song part")} onDismiss={close}>
      <View style={styles.tight}>
        <View style={[styles.wrap, { gap: 8 }]}>
          {["Verse", "Pre-Chorus", "Chorus", "Bridge", "Intro", "Ending"].map((kind) => {
            const value = nextSectionName(groups, kind);
            const translated = t(kind);
            const choice = translated === kind ? value : `${translated} (${value})`;
            return (
              <Row
                key={kind}
                label={choice}
                style={{
                  width: width < 312 * scale ? "100%" : "48.5%",
                  minHeight: 50,
                  borderWidth: 1,
                  borderColor: color.line,
                  borderRadius: radius.field,
                  justifyContent: "center",
                }}
                onPress={() => submit(value)}
              >
                <Text variant="label" style={styles.shrink}>
                  {choice}
                </Text>
              </Row>
            );
          })}
        </View>
        {custom === undefined ? (
          <Button tone="quiet" label={t("Other heading")} icon={PencilSimple} onPress={() => name("")} />
        ) : (
          <Reveal style={styles.tight}>
            <Field
              autoFocus
              label={t("Lyric heading (e.g. Verse 1)")}
              maxLength={80}
              value={custom}
              error={
                taken
                  ? t(
                      "To repeat {{section}}, use Song order. For different lyrics, use a different heading.",
                      {
                        section: label ?? "",
                      },
                    )
                  : undefined
              }
              onChangeText={name}
              onSubmitEditing={() => {
                if (!taken) submit(label);
              }}
            />
            <Button
              icon={Plus}
              tone="primary"
              label={t("Add song part")}
              disabled={!label || taken}
              onPress={() => submit(label)}
            />
          </Reveal>
        )}
      </View>
    </Sheet>
  );
}
