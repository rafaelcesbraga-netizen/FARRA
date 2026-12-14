import { EmptyState } from "@/components/ui/EmptyState";
import type { ReactNode } from "react";

/** Tela honesta para áreas que entram nas próximas etapas da construção. */
export function ComingNext({ icon, title, children }: { icon: ReactNode; title: string; children: ReactNode }) {
  return (
    <div className="px-4 pt-4">
      <EmptyState icon={icon} title={title}>
        {children}
        <span className="mt-3 block text-xs uppercase tracking-widest text-pink/80">Em construção</span>
      </EmptyState>
    </div>
  );
}
