import type { ReactNode } from "react";

export function EmptyState({ icon, title, children, action }: { icon: ReactNode; title: string; children?: ReactNode; action?: ReactNode }) {
  return (
    <div className="flex flex-col items-center rounded-[var(--radius-card)] border border-dashed border-line px-6 py-10 text-center">
      <span className="mb-4 flex size-14 items-center justify-center rounded-full bg-card text-pink">{icon}</span>
      <h3 className="text-lg font-semibold">{title}</h3>
      {children ? <div className="mt-1.5 max-w-xs text-sm text-muted">{children}</div> : null}
      {action ? <div className="mt-5">{action}</div> : null}
    </div>
  );
}
