import { useLayoutEffect, useState } from "react";

function current() {
  if (typeof document === "undefined") return { textScale: 1, reduced: false };
  return {
    textScale: Math.max(1, Number.parseFloat(getComputedStyle(document.documentElement).fontSize) / 16 || 1),
    reduced: matchMedia("(prefers-reduced-motion: reduce)").matches,
  };
}

export function useDisplayPreferences() {
  const [display, set] = useState(current);
  useLayoutEffect(() => {
    const media = matchMedia("(prefers-reduced-motion: reduce)");
    const measure = document.createElement("div");
    measure.ariaHidden = "true";
    Object.assign(measure.style, {
      position: "fixed",
      visibility: "hidden",
      width: "1rem",
      height: "1rem",
      pointerEvents: "none",
    });
    document.body.appendChild(measure);
    function update() {
      const next = current();
      set((last) => (last.reduced === next.reduced && last.textScale === next.textScale ? last : next));
    }
    const watch = new ResizeObserver(update);
    watch.observe(measure);
    media.addEventListener("change", update);
    return () => {
      media.removeEventListener("change", update);
      watch.disconnect();
      measure.remove();
    };
  }, []);
  return display;
}
