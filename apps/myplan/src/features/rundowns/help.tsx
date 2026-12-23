import { useState } from "react";
import { View } from "react-native";
import { Button, Row, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { Question } from "@/components/icons";
import { Disclosure, Reveal } from "@/components/motion";
import { Sheet } from "@/components/sheet";
import { useT } from "@/i18n";

export function QuickHelp({ compact = false, inline = false }: { compact?: boolean; inline?: boolean }) {
  const t = useT();
  const [open, show] = useState(false);
  const label = t("Quick help");
  return (
    <>
      {compact || inline ? (
        <Button
          onlyIcon={compact}
          small={inline}
          tone="quiet"
          icon={Question}
          label={label}
          onPress={() => show(true)}
        />
      ) : (
        <DetailAction icon={Question} label={label} action={() => show(true)} />
      )}
      {open && <Help title={label} close={() => show(false)} />}
    </>
  );
}

function Help({ title, close }: { title: string; close: () => void }) {
  const t = useT();
  const [current, select] = useState<number>();
  const topics = [
    [
      t("Where do I start?"),
      t("Open the service by date or choose Add rundown. Use a template to reuse the order."),
      t("Add one card for each song, reading or presentation. You can start with just the titles."),
    ],
    [
      t("How do I add slides?"),
      t("Select + next to the segment. Choose Presentation, then Upload from this device."),
      t("Already have a card? Open Files and upload. The first PDF or PPTX goes on the card at once."),
    ],
    [
      t("How do I check the lyrics?"),
      t("Open a song card. Choose a song or add lyrics. Check the verses in Song order."),
    ],
    [
      t("Can I close myPlan if the booth is offline?"),
      t(
        "Wait for myPlan to save your files and confirm the selection. The booth can then download them without this device.",
      ),
      t("For changes saved only on this device, reconnect and wait for myPlan to save them."),
    ],
    [t("What still needs work?"), t("Tap the percentage to see what is missing. Select an item to open it.")],
    [
      t("How do I preview or print?"),
      t(
        "Open More actions. Preview service leaves the audience screen unchanged. Print and export includes PDF.",
      ),
    ],
  ];
  return (
    <Sheet title={title} onDismiss={close}>
      <View style={styles.tight}>
        {topics.map(([question, ...answers], index) => {
          const expanded = index === current;
          return (
            <View key={question}>
              <Row
                label={question}
                accessibilityState={{ expanded }}
                onPress={() => select(expanded ? undefined : index)}
              >
                <Text variant="label" style={styles.fill}>
                  {question}
                </Text>
                <Disclosure open={expanded} />
              </Row>
              {expanded && (
                <Reveal style={{ gap: 8, paddingHorizontal: 10, paddingBottom: 12 }}>
                  {answers.map((answer) => (
                    <Text key={answer}>{answer}</Text>
                  ))}
                </Reveal>
              )}
            </View>
          );
        })}
      </View>
    </Sheet>
  );
}
