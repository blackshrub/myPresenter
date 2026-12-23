import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { View } from "react-native";
import { Button, Notice, styles, Text } from "@/components/controls";
import { Bell, CheckCircle } from "@/components/icons";
import { locale, useT } from "@/i18n";
import { canNotify, subscribePush } from "@/platform/push";
import { call } from "@/services/api/client";
import { color } from "@/theme/tokens";
import { useBooth } from "../booths/workspace";
import { useSession } from "./session";

export function DeliveryPreference() {
  const {
    me: { account },
  } = useSession();
  const { reachable } = useBooth();
  const t = useT();
  const name = t("File notifications");
  const [busy, wait] = useState(false);
  const [error, fail] = useState("");
  const language = locale().startsWith("id") ? "id" : "en";
  const blocked = t("Allow notifications in your device or browser settings.");
  const retry = t("Could not update notifications. Try again.");
  const client = useQueryClient();
  const key = ["file-receipts", account, language];
  const state = useQuery({
    queryKey: key,
    queryFn: async ({ signal }) => {
      const preference = await call("deliveryPreferences", { account, signal });
      if (!preference.enabled) return preference;
      // Check an existing grant without asking the OS for permission again.
      const subscription = await subscribePush(preference.publicKey, name, false);
      if (!subscription) return { ...preference, blocked: true };
      return call("enableDelivery", { account, signal, body: { ...subscription, language } });
    },
    enabled: reachable && canNotify,
    gcTime: 0,
  });
  const enabled = state.data?.enabled;
  const publicKey = state.data?.publicKey;
  if (!canNotify || !reachable) return null;
  async function change() {
    if (!publicKey || busy) return;
    wait(true);
    fail("");
    try {
      if (enabled) client.setQueryData(key, await call("disableDelivery", { account }));
      else {
        const subscription = await subscribePush(publicKey, name, true);
        if (!subscription) return fail(blocked);
        client.setQueryData(
          key,
          await call("enableDelivery", { account, body: { ...subscription, language } }),
        );
      }
    } catch {
      fail(retry);
    } finally {
      wait(false);
    }
  }
  return (
    <View style={styles.tight} testID="receipt-settings">
      <View style={[styles.wrap, { justifyContent: "space-between" }]}>
        <View style={styles.row}>
          {enabled ? <CheckCircle size={19} color={color.good} /> : <Bell size={19} />}
          <Text variant="label" style={styles.shrink}>
            {name}
          </Text>
        </View>
        <Button
          small
          testID="receipt-toggle"
          tone="quiet"
          label={t(state.isError ? "Try again" : enabled ? "Turn off" : "Turn on")}
          accessibilityLabel={t(
            state.isError ? "Try again" : enabled ? "Turn off file receipts" : "Turn on file receipts",
          )}
          busy={busy || state.isFetching}
          disabled={busy || state.isFetching}
          onPress={() => (state.isError ? void state.refetch() : void change())}
        />
      </View>
      <Text muted variant="small">
        {t(
          "Get a notification on this device when a booth downloads your file. It includes the booth and file names.",
        )}
      </Text>
      {(!!error || state.isError || (state.data && "blocked" in state.data)) && (
        <Notice tone="wait">{error || (state.isError ? retry : blocked)}</Notice>
      )}
    </View>
  );
}
