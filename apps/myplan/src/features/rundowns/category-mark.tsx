import { FormatMark, fileFormat } from "@/components/format-mark";
import type { Item, Snapshot } from "@/services/api/routes";
import { categoryIcons } from "./category-icons";
import { type attachmentsFor, canvaStatus, itemType } from "./model";

const ink = {
  liturgy: "#a05c12",
  song: "#7950ac",
  deck: "#3065a7",
  laptop: "#3065a7",
  scripture: "#19755a",
  media: "#b34360",
  plain: "#51657a",
  stage: "#51657a",
};
export function cardAppearance(card: Item, data: Snapshot, files: ReturnType<typeof attachmentsFor>) {
  const type = itemType(card, data.presentations);
  const sync = canvaStatus(data, card.presentation?.presentationId);
  const activeFiles = card.presentation || card.media ? files.filter((file) => file.usedBy === card.id) : [];
  const logo = sync
    ? ("canva" as const)
    : activeFiles.length === 1
      ? fileFormat(activeFiles[0].name)
      : undefined;
  return { type, sync, activeFiles, logo } as const;
}

export function CategoryMark({
  kind,
  format,
}: {
  kind: keyof typeof categoryIcons;
  format?: ReturnType<typeof cardAppearance>["logo"];
}) {
  if (format) return <FormatMark kind={format} />;
  const Icon = categoryIcons[kind];
  return <Icon size={22} color={ink[kind]} weight="bold" />;
}
