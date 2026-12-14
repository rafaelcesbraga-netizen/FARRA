"use client";

import { Eye, EyeOff } from "lucide-react";

export function PasswordToggle({ shown, onToggle }: { shown: boolean; onToggle: () => void }) {
  return (
    <button type="button" onClick={onToggle} className="text-muted hover:text-text" aria-label={shown ? "Esconder senha" : "Mostrar senha"}>
      {shown ? <EyeOff className="size-5" /> : <Eye className="size-5" />}
    </button>
  );
}
