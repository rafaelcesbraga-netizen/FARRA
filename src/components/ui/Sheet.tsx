"use client";

import { X } from "lucide-react";
import { useEffect, type ReactNode } from "react";
import { createPortal } from "react-dom";

/** Painel que sobe de baixo (estilo app nativo). Fecha tocando fora, no X ou com Esc. */
export function Sheet({ title, onClose, children, z = "z-50" }: { title: string; onClose: () => void; children: ReactNode; z?: string }) {
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    const prev = document.body.style.overflow;
    document.body.style.overflow = "hidden"; // a tela de trás não rola junto
    window.addEventListener("keydown", onKey);
    return () => {
      document.body.style.overflow = prev;
      window.removeEventListener("keydown", onKey);
    };
  }, [onClose]);

  if (typeof document === "undefined") return null;
  // portal no <body>: o painel fica sempre por cima de tudo, inclusive do menu de baixo
  return createPortal(
    <div className={`fixed inset-0 ${z} flex items-end justify-center bg-black/60 backdrop-blur-[2px] animate-fade`} role="dialog" aria-modal aria-label={title} onClick={onClose}>
      <div
        className="w-full max-w-md max-h-[85dvh] overflow-y-auto overscroll-contain rounded-t-3xl border-t border-white/10 bg-bg-2 p-5 pb-8 safe-bottom animate-sheet"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="mx-auto -mt-2 mb-3 h-1 w-10 rounded-full bg-white/15" aria-hidden />
        <div className="mb-4 flex items-center justify-between">
          <h2 className="text-lg font-bold">{title}</h2>
          <button type="button" onClick={onClose} aria-label="Fechar" className="flex size-9 items-center justify-center rounded-full bg-card text-muted transition active:scale-90">
            <X className="size-5" />
          </button>
        </div>
        {children}
      </div>
    </div>,
    document.body,
  );
}
