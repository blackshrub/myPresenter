import { useState } from "react";
import { View } from "react-native";
import { Button, Text } from "@/components/controls";
import { DownloadSimple } from "@/components/icons";
import { useBooth } from "@/features/booths/workspace";
import { useT } from "@/i18n";
import { download } from "@/platform/files";
import { endpoint } from "@/services/api/client";
import type { Original } from "@/services/api/routes";
import { useDrafts } from "@/services/sync/workspace";
import { color } from "@/theme/tokens";

export function DownloadOriginal({ file }: { file: Original }) {
  const { booth, reachable } = useBooth();
  const { account } = useDrafts();
  const t = useT();
  const [busy, setBusy] = useState(false);
  const [failed, fail] = useState(false);
  async function save() {
    if (!file.version || busy) return;
    setBusy(true);
    fail(false);
    try {
      await download(endpoint("original", { id: booth.id, version: file.version }), file.name, account);
    } catch {
      fail(true);
    } finally {
      setBusy(false);
    }
  }
  if (!file.version)
    return (
      <Text variant="caption" muted>
        {t("Syncing file")}
      </Text>
    );
  return (
    <View>
      <Button
        label={t("Download {{name}}", { name: file.name })}
        icon={DownloadSimple}
        onlyIcon
        tone="quiet"
        busy={busy}
        disabled={!reachable}
        onPress={() => void save()}
      />
      {failed && (
        <Text variant="caption" tone={color.danger} accessibilityLiveRegion="polite">
          {t("Try again")}
        </Text>
      )}
    </View>
  );
}
