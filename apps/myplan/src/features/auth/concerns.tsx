import { useState } from "react";
import { View } from "react-native";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import { Check, Flag } from "@/components/icons";
import { Disclosure, Reveal } from "@/components/motion";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { call, isUnauthorized } from "@/services/api/client";
import type { Concern, SafetyReport } from "@/services/api/routes";
import { boothName, useBooth } from "../booths/workspace";
import { localTimestamp } from "../rundowns/model";
import { Rules } from "./guidelines";

export function ReportConcern({ dismiss, documentName }: { dismiss: () => void; documentName?: string }) {
  const t = useT();
  const { booth } = useBooth();
  const [kind, setKind] = useState<Concern["kind"]>("content");
  const [content, setContent] = useState(documentName?.slice(0, 140) ?? "");
  const [person, setPerson] = useState("");
  const [details, setDetails] = useState("");
  const [busy, setBusy] = useState(false);
  const [exit, leave] = useSheetExit();
  const [sent, setSent] = useState(false);
  const [error, setError] = useState("");
  const [rules, setRules] = useState(false);
  const subject = (kind === "person" ? person : content).trim();
  const context = [boothName(booth), documentName].filter(Boolean).join(" · ").slice(0, 300);
  async function send() {
    if (!subject || !details.trim() || busy) return;
    setError("");
    setBusy(true);
    try {
      await call("reportConcern", { body: { kind, subject, details: details.trim(), context } });
      setSent(true);
    } catch (e) {
      setError(problem(e));
    } finally {
      setBusy(false);
    }
  }
  return (
    <Sheet exitRef={exit} title={t("Report a concern")} onDismiss={dismiss} locked={busy}>
      {sent ? (
        <View style={styles.stack}>
          <Notice tone="ok">{t("Report received")}</Notice>
          <Text>{t("An administrator will review your report. It is not posted to the rundown.")}</Text>
          <Button label={t("Done")} onPress={() => leave(dismiss)} />
        </View>
      ) : (
        <>
          <Text muted>
            {t("Only administrators receive your name and report. Leave out passwords and sign-in codes.")}
          </Text>
          <View style={styles.row}>
            {(["content", "person"] as const).map((value) => (
              <View key={value} style={styles.fill}>
                <Row
                  selected={kind === value}
                  disabled={busy}
                  label={t(value === "content" ? "Content" : "Person")}
                  onPress={() => setKind(value)}
                >
                  <Text style={styles.fill} variant="label">
                    {t(value === "content" ? "Content" : "Person")}
                  </Text>
                  {kind === value && <Check size={18} />}
                </Row>
              </View>
            ))}
          </View>
          <Field
            label={kind === "person" ? t("Name of the person") : t("Card, file or service name")}
            value={kind === "person" ? person : content}
            onChangeText={kind === "person" ? setPerson : setContent}
            maxLength={140}
            editable={!busy}
          />
          <Field
            multiline
            label={t("What happened?")}
            helper={subject === documentName ? boothName(booth) : context}
            maxLength={1200}
            value={details}
            onChangeText={setDetails}
            editable={!busy}
          />
          {error ? <Notice tone="fault">{error}</Notice> : null}
          <Button
            tone="primary"
            label={t("Send report")}
            busy={busy}
            disabled={!details.trim() || !subject}
            onPress={() => void send()}
          />
          <Row
            label={t("Team guidelines")}
            accessibilityState={{ expanded: rules }}
            onPress={() => setRules(!rules)}
          >
            <Text style={styles.fill}>{t("Team guidelines")}</Text>
            <Disclosure open={rules} />
          </Row>
          {rules && (
            <Reveal>
              <Rules />
            </Reveal>
          )}
        </>
      )}
    </Sheet>
  );
}

export function ReportInbox({ lookup, expire }: { lookup: (name: string) => void; expire: () => void }) {
  const t = useT();
  const [open, setOpen] = useState(false);
  const [items, setItems] = useState<SafetyReport[]>([]);
  const [exit, leave] = useSheetExit();
  const [selected, setSelected] = useState<SafetyReport>();
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [outcome, setOutcome] = useState<"acted" | "dismissed">();
  async function load() {
    if (busy) return;
    setBusy(true);
    setError("");
    try {
      if (selected && outcome) {
        await call("resolveReport", { path: { report: selected.id }, body: { outcome } });
        leave(() => {
          setSelected(undefined);
          setOutcome(undefined);
        });
      }
      setItems(await call("listReports"));
      setOpen(true);
    } catch (e) {
      if (isUnauthorized(e)) {
        expire();
        return;
      }
      setError(problem(e));
    } finally {
      setBusy(false);
    }
  }
  return (
    <>
      <Row
        label={t("Reports")}
        disabled={busy}
        accessibilityState={{ expanded: open }}
        onPress={() => (open ? setOpen(false) : void load())}
      >
        <Flag size={20} />
        <Text variant="label" style={styles.fill}>
          {t("Reports")}
        </Text>
        <Disclosure open={open} />
      </Row>
      {error && !selected ? <Notice tone="fault">{error}</Notice> : null}
      {open && (
        <Reveal style={styles.tight}>
          {!items.length ? (
            <Text muted>{t("No open reports.")}</Text>
          ) : (
            items.map((item) => (
              <Row
                key={item.id}
                label={item.subject}
                onPress={() => {
                  setError("");
                  setSelected(item);
                }}
              >
                <View style={styles.fill}>
                  <Text variant="label">{item.subject}</Text>
                  <Text muted variant="small">
                    {t(item.kind === "person" ? "Person" : "Content")} · {localTimestamp(item.created * 1000)}
                  </Text>
                </View>
              </Row>
            ))
          )}
          <Button tone="quiet" small busy={busy} label={t("Refresh reports")} onPress={() => void load()} />
        </Reveal>
      )}
      {selected && (
        <Sheet
          exitRef={exit}
          title={t(selected.kind === "person" ? "Person" : "Content")}
          locked={busy}
          onDismiss={() => {
            setSelected(undefined);
            setOutcome(undefined);
            setError("");
          }}
        >
          <Text variant="heading" selectable>
            {selected.subject}
          </Text>
          {!!selected.context && <Text muted>{selected.context}</Text>}
          <Text selectable>{selected.details}</Text>
          <Text variant="small" muted>
            {t("Reported by {{name}}", { name: selected.name })} · {localTimestamp(selected.created * 1000)}
          </Text>
          <View style={styles.line} />
          {selected.kind === "person" && (
            <Button
              label={t("Find this member")}
              disabled={busy}
              onPress={() =>
                leave(() => {
                  lookup(selected.subject);
                  setSelected(undefined);
                  setOutcome(undefined);
                })
              }
            />
          )}
          <Text muted>
            {t(
              "Review the source first. Remove unsafe material or revoke access as needed. Closing this report only records your decision.",
            )}
          </Text>
          {(["acted", "dismissed"] as const).map((choice) => (
            <Row
              key={choice}
              disabled={busy}
              label={t(choice === "acted" ? "Action taken" : "No violation")}
              selected={outcome === choice}
              onPress={() => setOutcome(choice)}
            >
              <Text style={styles.fill}>{t(choice === "acted" ? "Action taken" : "No violation")}</Text>
              {choice === outcome && <Check size={18} />}
            </Row>
          ))}
          {error ? <Notice tone="fault">{error}</Notice> : null}
          <Button
            tone="primary"
            busy={busy}
            disabled={!outcome}
            label={t("Close report")}
            onPress={() => void load()}
          />
        </Sheet>
      )}
    </>
  );
}
