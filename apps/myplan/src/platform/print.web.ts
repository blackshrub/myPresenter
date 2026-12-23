import { useEffect, useEffectEvent } from "react";

// Browsers can start printing from the system menu, the keyboard or our
// button. Mount the same escaped print document only for the print operation.
export function usePrint(html: () => string, busy: boolean) {
  const current = useEffectEvent(html);
  useEffect(() => {
    let paper: HTMLElement | undefined;
    const clear = () => {
      paper?.remove();
      paper = undefined;
    };
    function before() {
      clear();
      if (busy) return;
      const parsed = new DOMParser().parseFromString(current(), "text/html");
      const article = parsed.getElementById("paper");
      if (!article) return;
      const style = document.createElement("style");
      style.textContent =
        (parsed.querySelector("style")?.textContent || "") +
        "@media screen{#paper{display:none}} @media print{html,body{height:auto!important;overflow:visible!important;display:block!important}body>:not(#paper){display:none!important}dialog::backdrop{background:none!important}}";
      article.prepend(style);
      document.body.append(article);
      paper = article;
    }
    function key(e: KeyboardEvent) {
      if (busy && (e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "p") e.preventDefault();
    }
    window.addEventListener("beforeprint", before);
    window.addEventListener("afterprint", clear);
    window.addEventListener("keydown", key);
    return () => {
      window.removeEventListener("beforeprint", before);
      window.removeEventListener("afterprint", clear);
      window.removeEventListener("keydown", key);
      clear();
    };
  }, [busy]);
  return {
    print: async () => {
      if (!busy) window.print();
    },
    systemPdf: true,
    pdf: async (name: string) => {
      if (busy) return;
      const title = document.title;
      try {
        document.title = name;
        window.print();
      } finally {
        document.title = title;
      }
    },
  };
}
