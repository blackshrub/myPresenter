import i18next from "i18next";
import { useCallback } from "react";
import { initReactI18next, useTranslation } from "react-i18next";
import { getPref, setPref } from "@/platform/preferences";
import id from "./id.json";

const automatic = Intl.DateTimeFormat().resolvedOptions().locale.startsWith("id") ? "id" : "en";
void i18next.use(initReactI18next).init({
  resources: { en: { translation: {} }, id: { translation: id } },
  fallbackLng: "en",
  lng: getPref("language") ?? automatic,
  initAsync: false,
  keySeparator: false,
  nsSeparator: false,
  interpolation: { escapeValue: false },
});
export type Locale = "en" | "id";
export const locale = () => (i18next.language === "id" ? "id-ID" : "en-GB");
export function useLocale() {
  const { i18n } = useTranslation();
  return i18n.language === "id" ? "id-ID" : "en-GB";
}
export function language(value: Locale) {
  setPref("language", value);
  void i18next.changeLanguage(value);
}
export function t(key: string, vars?: Record<string, string | number>): string {
  return String(i18next.t(key, { defaultValue: key, ...vars }));
}
export function useT() {
  // The compiler can memoize a label for the lifetime of its translator.
  // Use react-i18next's language-bound function as the dependency.
  const { t: translate } = useTranslation();
  return useCallback(
    (key: string, vars?: Record<string, string | number>) =>
      String(translate(key, { defaultValue: key, ...vars })),
    [translate],
  );
}

export function duration(value: number | null | undefined) {
  return value == null ? "—" : `${Math.floor(value / 60)}:${String(value % 60).padStart(2, "0")}`;
}
