import { File } from "expo-file-system";
import { printAsync, printToFileAsync } from "expo-print";
import { shareAsync } from "expo-sharing";
import { exportFile } from "./files";
export function usePrint(html: () => string, busy: boolean) {
  return {
    print: async () => {
      if (!busy) await printAsync({ html: html() });
    },
    systemPdf: false,
    pdf: async (name: string) => {
      if (busy) return;
      const result = await printToFileAsync({ html: html() });
      const file = exportFile(`${name}.pdf`);
      await new File(result.uri).move(file);
      await shareAsync(file.uri, { mimeType: "application/pdf", UTI: "com.adobe.pdf" });
    },
  };
}
