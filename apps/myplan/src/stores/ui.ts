import { useEffect } from "react";
import { create } from "zustand";

type UI = {
  active: boolean;
  generation: number;
  presence: (active: boolean) => void;
  panel: "" | "booth" | "pair" | "rename";
  show: (panel: UI["panel"]) => void;
  // A downloaded version that waits for an answer.
  update?: { apply: () => void; later: () => void };
};
export const useUI = create<UI>((set) => ({
  active: true,
  generation: 0,
  presence: (active) => set((s) => ({ active, generation: s.generation + 1 })),
  panel: "",
  show: (panel) => set({ panel }),
}));

// Work that a restart into a new version would interrupt.
const holds = new Set<object>();
export const held = () => holds.size > 0;
export function useHold(on: boolean) {
  useEffect(() => {
    if (!on) return;
    const hold = {};
    holds.add(hold);
    return () => {
      holds.delete(hold);
    };
  }, [on]);
}
