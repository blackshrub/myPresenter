import { View } from "react-native";
import { styles, Text } from "@/components/controls";
import { useLayout } from "@/components/layout";
import { useT } from "@/i18n";
import type { Attachment, FileActivity } from "@/services/api/routes";
import { useFileActivity } from "@/services/sync/connection";
import { color } from "@/theme/tokens";

function matches(file: Attachment, tick: FileActivity["download"] | null) {
  return (
    !file.arrived && file.id === tick?.id && file.version === tick.version && tick.transferred <= file.bytes
  );
}

function percent(bytes: number, total: number) {
  return Math.min(99, Math.floor((100 * bytes) / total));
}

// Keep the revision suffix and extension visible, even on narrow screens.
// The Files panel always shows the complete filename.
export function transferName(name: string, limit: number) {
  const chars = Array.from(name);
  if (chars.length <= limit) return name;
  const tail = Math.min(12, Math.floor(limit / 3));
  return `${chars
    .slice(0, limit - tail - 1)
    .join("")
    .trimEnd()}…${chars.slice(-tail).join("")}`;
}

// Reserve the picture's footprint while the selected material is being prepared.
// An outline never acts as a thumbnail or a play target.
export function PendingSlide() {
  return (
    <View
      accessible={false}
      style={{
        width: 48,
        height: 29,
        padding: 4,
        flexDirection: "row",
        gap: 4,
        borderWidth: 1,
        borderColor: color.edge,
        backgroundColor: color.panel,
        borderRadius: 4,
      }}
    >
      <View style={{ flex: 1, justifyContent: "center", gap: 3 }}>
        <View style={{ height: 3, width: "80%", backgroundColor: color.field, opacity: 0.58 }} />
        <View style={{ height: 2, backgroundColor: color.edge }} />
      </View>
      <View style={{ width: 14, borderRadius: 2, backgroundColor: color.line }} />
    </View>
  );
}

export function useBoothDownload(booth: string, files: Attachment[]) {
  return useFileActivity(booth, ({ download }) =>
    files.some((file) => matches(file, download)) ? download : null,
  );
}

export function activityLabel(
  t: ReturnType<typeof useT>,
  transferred: number,
  bytes: number,
  outgoing = false,
) {
  if (transferred >= bytes) return t(outgoing ? "myPlan is checking the file" : "Booth is checking the file");
  return t(outgoing ? "Booth to myPlan · {{percent}}%" : "Booth download · {{percent}}%", {
    percent: percent(transferred, bytes),
  });
}

// A transfer on a different card must not interrupt editing or move keyboard focus.
export function TransferStrip({ booth, files }: { booth: string; files: Attachment[] }) {
  const t = useT();
  const { editorWidth, scale } = useLayout();
  const active = useFileActivity(booth, (activity) => activity);
  const down = active?.download;
  const up = active?.upload;
  const receiving = down && files.find((file) => matches(file, down));
  if (!up && !receiving) return null;
  const rows = [
    ...(receiving && down
      ? [{ name: receiving.name, bytes: receiving.bytes, transferred: down.transferred, outgoing: false }]
      : []),
    ...(up ? [{ ...up, outgoing: true }] : []),
  ];
  return (
    <View style={{ gap: 6, paddingHorizontal: 16, paddingBottom: 8 }}>
      {rows.map((row) => {
        return (
          <View
            key={row.outgoing ? "up" : "down"}
            style={editorWidth < 360 * scale ? { gap: 2 } : styles.row}
          >
            <Text
              variant="caption"
              tone={color.body}
              numberOfLines={1}
              style={editorWidth < 360 * scale ? undefined : styles.fill}
              accessibilityLabel={row.name}
            >
              {transferName(row.name, Math.max(15, Math.floor((editorWidth / scale - 170) / 8)))}
            </Text>
            <Text
              variant="caption"
              tone={color.info}
              style={{ fontVariant: ["tabular-nums"], flexShrink: 0 }}
            >
              {activityLabel(t, row.transferred, row.bytes, row.outgoing)}
            </Text>
          </View>
        );
      })}
    </View>
  );
}
