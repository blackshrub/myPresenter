import { Image, View } from "react-native";

const marks = {
  canva: require("../../assets/formats/canva.png"),
  drive: require("../../assets/formats/drive.png"),
  pdf: require("../../assets/formats/pdf.png"),
  pptx: require("../../assets/formats/pptx.png"),
};

// Decorative only. The neighbouring label always names the source or file.
export function FormatMark({ kind, size = 22 }: { kind: keyof typeof marks; size?: number }) {
  return (
    <Image
      accessible={false}
      aria-hidden
      source={marks[kind]}
      resizeMode="contain"
      testID={`format-${kind}`}
      style={{ width: size, height: size, flexShrink: 0 }}
    />
  );
}
export function SourceMarks({ drive, canva }: { drive: boolean; canva: boolean }) {
  return (
    <View aria-hidden style={{ flexDirection: "row", gap: 6, alignItems: "center", flexShrink: 0 }}>
      {drive && <FormatMark kind="drive" />}
      {canva && <FormatMark kind="canva" />}
    </View>
  );
}
export function FileMark({ name }: { name: string }) {
  const kind = fileFormat(name);
  return kind ? <FormatMark kind={kind} /> : null;
}
export function fileFormat(name: string) {
  if (/\.pdf$/i.test(name)) return "pdf";
  if (/\.pptx$/i.test(name)) return "pptx";
}
