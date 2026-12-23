import { Platform } from "react-native";

export const color = {
  ink: "#191919",
  brand: "#12584e",
  mist: "#e7f3ef",
  body: "#303c3b",
  muted: "#586563",
  line: "#e0e8e5",
  edge: "#cacbd0",
  field: "#85888e",
  page: "#ffffff",
  panel: "#f5f8f7",
  hover: "#eef4f2",
  selected: "#e1f0eb",
  faint: "#fbfbfc",
  good: "#11683f",
  goodBg: "#eaf6ef",
  danger: "#a3202d",
  dangerBg: "#fff0f0",
  wait: "#875207",
  waitBg: "#fff5dd",
  info: "#11665d",
  focus: "#097569",
};
export const radius = { control: 12, field: 10, panel: 16, sm: 6 };
export const space = { xs: 4, sm: 8, md: 12, lg: 16, xl: 24, xxl: 32 };
export const motion = { press: 80, transition: 170, travel: 245, title: 320, reveal: 220 };
export const font = Platform.select({
  web: 'Inter, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif',
  default: undefined,
});
export const breakpoint = { rail: 1050, inspector: 760, compact: 620 };
