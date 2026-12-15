"use client";

import { useEffect } from "react";

/** Liga a opção "Reduzir animações" na página inteira (inclusive nos painéis). */
export function ReduceMotion({ on }: { on: boolean }) {
  useEffect(() => {
    document.documentElement.toggleAttribute("data-reduce-motion", on);
  }, [on]);
  return null;
}
