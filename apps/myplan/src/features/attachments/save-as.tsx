import { useEffect, useRef, useState } from "react";
import { View } from "react-native";
import { Button, Notice, Row, styles, Text } from "@/components/controls";
import { FileMark } from "@/components/format-mark";
import { Check } from "@/components/icons";
import { Disclosure, Reveal } from "@/components/motion";
import { Sheet } from "@/components/sheet";
import { type FileReview, usePlan } from "@/features/rundowns/edit";
import { attachmentsFor, categoryOf, locked, titleOf } from "@/features/rundowns/model";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { focusAction } from "@/platform/focus";
import type { Attachment } from "@/services/api/routes";
import { useTransfers } from "./provider";
import { size } from "./transfers";

// Keep the selected revision even if a speaker submits an update during review.
export function SaveAs({ review }: { review: FileReview }) {
  const { doc, data, tab, cards, job, flush, reachable, editable, choose, show } = usePlan();
  const uploads = useTransfers();
  const t = useT();
  const { source } = review;
  const item = cards.find((card) => card.id === review.item);
  const files = item ? attachmentsFor(data, doc, item) : [];
  const [target, select] = useState(review.replace);
  const [open, expand] = useState(false);
  const [busy, wait] = useState(false);
  const [error, report] = useState("");
  const stale = target && !files.some((f) => f.id === target.id && f.version === target.version);
  const deck =
    item && categoryOf(item, data.presentations)?.id === "PPT" && data.features.includes("planMaterials");
  const limit =
    deck && /\.(png|jpe?g|webp)$/i.test(source.name)
      ? 24
      : deck && /\.mp4$/i.test(source.name)
        ? Math.min(24, 8 + files.filter((f) => f.mime.startsWith("image/")).length)
        : 8;
  const full = files.length >= limit;
  const writable = item && editable && !locked(item);
  const blocked = !writable || stale || (!target && full);
  const label = (file?: Attachment) =>
    file ? t("Replace {{name}}", { name: file.name }) : t("New attachment");
  const returnToFiles = useRef(false);
  useEffect(() => {
    focusAction("save-as", true);
    // On a phone the inspector mounts after the closing animation commits.
    return () => {
      if (returnToFiles.current) focusAction("attach", true);
    };
  }, []);
  function close() {
    if (!item) return show("");
    returnToFiles.current = true;
    choose(item.id, "materials");
  }
  async function save() {
    if (!item || busy || blocked) return;
    wait(true);
    report("");
    try {
      if (job && reachable) await flush();
      await uploads.add({ tab, doc: doc.id, item: item.id }, [source], target);
      close();
    } catch (e) {
      report(problem(e));
      wait(false);
    }
  }
  return (
    <Sheet title={t("Save as")} onDismiss={close} locked={busy}>
      <View style={styles.tight}>
        {item && (
          <Text variant="small" muted>
            {titleOf(item, data.presentations)}
          </Text>
        )}
        <View style={styles.row}>
          <FileMark name={source.name} />
          <Text style={styles.fill} variant="label" selectable>
            {source.name} · {size(source.bytes)}
          </Text>
        </View>
      </View>
      {writable ? (
        <View style={styles.tight}>
          <Row
            testID="save-as"
            label={label(target)}
            accessibilityState={{ expanded: open }}
            style={styles.panel}
            disabled={busy}
            onPress={() => expand(!open)}
          >
            <Text style={styles.fill}>{label(target)}</Text>
            <Disclosure open={open} />
          </Row>
          {open && (
            <Reveal style={styles.tight}>
              {[...(full ? [] : [undefined]), ...files].map((file) => {
                const selected = !stale && file?.id === target?.id;
                return (
                  <Row
                    key={file?.id ?? "new"}
                    label={file?.name ?? t("New attachment")}
                    selected={selected}
                    accessibilityState={{ selected }}
                    onPress={() => {
                      select(file);
                      report("");
                      expand(false);
                      focusAction("save-as", true);
                    }}
                  >
                    {file && <FileMark name={file.name} />}
                    <View style={styles.fill}>
                      <Text>{file?.name ?? t("New attachment")}</Text>
                      {!!file && (
                        <Text variant="small" muted>
                          {size(file.bytes)}
                        </Text>
                      )}
                    </View>
                    {selected && <Check size={18} />}
                  </Row>
                );
              })}
            </Reveal>
          )}
          {stale ? (
            <Notice tone="wait">{t("This file changed. Select a destination again.")}</Notice>
          ) : target ? (
            <Text variant="small" muted>
              {t("The previous file stays available until myPlan accepts the replacement.")}
            </Text>
          ) : (
            full && <Notice tone="wait">{t("This card is full. Choose a file to replace.")}</Notice>
          )}
        </View>
      ) : (
        <Notice tone="wait">
          {t(
            !item
              ? "This item is no longer available."
              : editable
                ? "This card is locked."
                : "This rundown is locked.",
          )}
        </Notice>
      )}
      {!!error && <Notice tone="fault">{error}</Notice>}
      <View style={[styles.wrap, { justifyContent: "flex-end" }]}>
        <Button label={t("Cancel")} disabled={busy} onPress={close} />
        <Button
          label={t(target ? "Replace file" : "Attach file")}
          tone="primary"
          busy={busy}
          disabled={!!blocked || open}
          onPress={() => void save()}
        />
      </View>
    </Sheet>
  );
}
