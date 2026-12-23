import { useRouter } from "expo-router";
import { useState } from "react";
import { Linking, ScrollView, View } from "react-native";
import { Choices } from "@/components/choices";
import { Notice, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { Flag, Info, Lock, SignOut } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Confirm, useSheetExit } from "@/components/sheet";
import { language, locale, useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { apiOrigin } from "@/platform/credentials";
import { color } from "@/theme/tokens";
import { BoothButton, useBooth } from "../booths/workspace";
import { ReportConcern } from "./concerns";
import { DeliveryPreference } from "./delivery";
import { useSession } from "./session";

export function Account() {
  const t = useT();
  const { me, signOut } = useSession();
  const { reachable } = useBooth();
  const { gutter, rail } = useLayout();
  const router = useRouter();
  const [report, setReport] = useState(false);
  const [exit, leave] = useSheetExit();
  const [confirm, setConfirm] = useState(false);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  async function openPrivacy() {
    setError("");
    try {
      await Linking.openURL(`${apiOrigin()}/privacy.html${locale().startsWith("en") ? "#en" : ""}`);
    } catch {
      setError(t("Open plan.gkbj.org/privacy.html in your browser."));
    }
  }
  async function signOutNow() {
    setBusy(true);
    try {
      await signOut();
      router.replace("/");
    } catch (e) {
      setError(problem(e));
    } finally {
      setConfirm(false);
      setBusy(false);
    }
  }
  return (
    <ScrollView
      contentContainerStyle={{ padding: gutter, gap: 24, width: "100%", maxWidth: 680, alignSelf: "center" }}
    >
      <Reveal style={styles.tight}>
        <Text tone={color.brand} variant="label">
          {t("Account")}
        </Text>
        <Text accessibilityRole="header" variant="title">
          {me.name}
        </Text>
      </Reveal>
      {!rail && (
        <View style={styles.tight}>
          <Text variant="label">{t("Booth")}</Text>
          <BoothButton />
        </View>
      )}
      <View style={styles.tight}>
        <Text variant="label">{t("Language")}</Text>
        <Choices
          label={t("Language")}
          options={
            [
              { id: "id", label: "Bahasa Indonesia" },
              { id: "en", label: "English" },
            ] as const
          }
          value={locale().startsWith("en") ? "en" : "id"}
          onChange={language}
        />
      </View>
      <DeliveryPreference />
      <View style={styles.line} />
      <View style={styles.tight}>
        <DetailAction label={t("Privacy and support")} action={() => void openPrivacy()} icon={Info} />
        <DetailAction label={t("Report a concern")} action={() => setReport(true)} icon={Flag} />
        <DetailAction label={t("Admin access")} action={() => router.push("/admin")} icon={Lock} />
      </View>
      <View style={styles.tight}>
        <View style={styles.line} />
        {!reachable && <Notice tone="wait">{t("Reconnect to sign out securely.")}</Notice>}
        {error ? <Notice tone="fault">{error}</Notice> : null}
        <DetailAction
          direct
          danger
          label={t("Sign out")}
          icon={SignOut}
          disabled={!reachable}
          action={() => setConfirm(true)}
        />
      </View>
      {report && <ReportConcern dismiss={() => setReport(false)} />}
      {confirm && (
        <Confirm
          exitRef={exit}
          title={t("Sign out of myPlan?")}
          action={t("Sign out")}
          onCancel={() => setConfirm(false)}
          onConfirm={() => leave(() => void signOutNow())}
          busy={busy}
        >
          {t("Transfers on this device will pause. Sign in with the same account to recover your work.")}
        </Confirm>
      )}
    </ScrollView>
  );
}
