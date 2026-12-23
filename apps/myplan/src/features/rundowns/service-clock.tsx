import { useState } from "react";
import { View } from "react-native";
import { Row, styles, Text } from "@/components/controls";
import { Check } from "@/components/icons";
import { Disclosure, Reveal } from "@/components/motion";
import { useT } from "@/i18n";
import { useService } from "@/services/sync/connection";
import { color } from "@/theme/tokens";
import { usePlan } from "./edit";
import { finishTime } from "./finish-time";
import { liveClock, titleOf } from "./model";

export function ServiceClock() {
  const { doc, data, booth, job, pending, reachable } = usePlan();
  const visit = useService(booth.id, (v) => (v?.document === doc.id ? v : null));
  const t = useT();
  const [expanded, expand] = useState(false);
  const [omit, simulate] = useState<{ run: number; id: string; revision: string }>();
  if (job || pending)
    return (
      <Text variant="small" muted>
        {t("Live timing needs a confirmed rundown.")}
      </Text>
    );
  if (!visit || !reachable || !data.confirmed || "stale" in visit) {
    return (
      <Text variant="small" tone={color.wait} accessibilityLiveRegion="polite">
        {visit?.second != null
          ? t("Waiting for the booth · Last update {{time}}", { time: liveClock(visit.second) })
          : t("Waiting for the booth")}
      </Text>
    );
  }
  const actual = finishTime(doc, visit);
  if (!actual)
    return (
      <Text variant="small" muted>
        {t("Waiting for the matching rundown.")}
      </Text>
    );
  const { end, diff, later } = actual;
  const selected =
    omit?.run === visit.run && omit.revision === visit.revision && later.some((i) => i.id === omit.id)
      ? omit.id
      : "";
  const estimate = selected ? finishTime(doc, visit, selected)?.end : null;
  const question = t("What if we skip a card?");
  return (
    <View
      testID="service-clock"
      style={{
        gap: 6,
        borderRadius: 12,
        paddingHorizontal: 12,
        paddingTop: 12,
        paddingBottom: 6,
        backgroundColor: color.goodBg,
      }}
    >
      <View style={[styles.wrap, { justifyContent: "space-between" }]}>
        <Text variant="label" tone={color.good}>
          {t("Live · Service {{run}}", { run: visit.run })}
        </Text>
        {end != null && (
          <Text variant="label" style={{ fontVariant: ["tabular-nums"] }}>
            {t("Estimated end {{time}}", { time: liveClock(end) })}
          </Text>
        )}
      </View>
      <View style={[styles.wrap, { alignItems: "flex-start", justifyContent: "space-between" }]}>
        <View style={{ flexGrow: 1, flexBasis: 170, gap: 2 }}>
          <Text variant="label">
            {actual.group.name} · {titleOf(actual.current, data.presentations)}
          </Text>
          {!!actual.next && (
            <Text variant="small" muted>
              {t("Up next · {{name}}", { name: actual.next.name })}
            </Text>
          )}
        </View>
        {end == null ? (
          <Text variant="small" muted>
            {t("End time needs card durations.")}
          </Text>
        ) : (
          diff != null && (
            <Text variant="small" tone={diff > 0 ? color.wait : color.good}>
              {diff === 0
                ? t("On time")
                : t(diff > 0 ? "{{minutes}} min late" : "{{minutes}} min early", { minutes: Math.abs(diff) })}
            </Text>
          )
        )}
      </View>
      {end != null && later.length > 0 && (
        <>
          <Row
            label={question}
            accessibilityState={{ expanded }}
            style={{
              minHeight: 44,
              paddingHorizontal: 0,
              paddingVertical: 6,
              justifyContent: "space-between",
            }}
            onPress={() => expand(!expanded)}
          >
            <Text variant="label">{question}</Text>
            <Disclosure open={expanded} />
          </Row>
          {expanded && (
            <Reveal style={styles.tight}>
              <Text variant="small" tone={color.good} accessibilityLiveRegion="polite">
                {estimate == null
                  ? t("Choose a later card. This estimate leaves the rundown unchanged.")
                  : t("Estimated end {{time}} · Rundown unchanged", { time: liveClock(estimate) })}
              </Text>
              {later.map((card) => {
                const name = titleOf(card, data.presentations);
                return (
                  <Row
                    key={card.id}
                    label={t("Estimate without {{name}}", { name })}
                    selected={selected === card.id}
                    onPress={() =>
                      simulate(
                        selected === card.id
                          ? undefined
                          : { id: card.id, run: visit.run, revision: visit.revision },
                      )
                    }
                    style={{ minHeight: 44, justifyContent: "space-between" }}
                  >
                    <Text>{name}</Text>
                    {selected === card.id && <Check color={color.good} size={19} />}
                  </Row>
                );
              })}
            </Reveal>
          )}
        </>
      )}
    </View>
  );
}
