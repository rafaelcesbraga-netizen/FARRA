"use client";

import { X } from "lucide-react";
import type { ReactNode } from "react";

/** Painel que sobe de baixo (estilo app nativo). */
export function Sheet({ title, onClose, children, z = "z-50" }: { title: string; onClose: () => void; children: ReactNode; z?: string }) {
  return (
    <div className={`fixed inset-0 ${z} flex items-end justify-center bg-black/60`} role="dialog" aria-modal aria-label={title} onClick={onClose}>
      <div className="w-full max-w-md max-h-[85dvh] overflow-y-auto rounded-t-3xl border-t border-white/10 bg-bg-2 p-5 pb-8 safe-bottom animate-rise" onClick={(e) => e.stopPropagation()}>
        <div className="mb-4 flex items-center justify-between">
          <h2 className="text-lg font-bold">{title}</h2>
          <button type="button" onClick={onClose} aria-label="Fechar" className="flex size-9 items-center justify-center rounded-full bg-card text-muted">
            <X className="size-5" />
          </button>
        </div>
        {children}
      </div>
    </div>
  );
}
