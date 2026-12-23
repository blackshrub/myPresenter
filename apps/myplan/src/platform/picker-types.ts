import type { ReactNode } from "react";

// The form owns the calendar date and clock time. A system picker edits
// those wall-clock values without converting them to a different time zone.
export type PickerProps = {
  label: string;
  mode: "date" | "time";
  value: string;
  onChoose: (value: string) => void;
  suggested: string;
  trigger: (open: () => void) => ReactNode;
};
