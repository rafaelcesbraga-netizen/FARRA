"use client";

import { BellRing, Share } from "lucide-react";
import { usePush } from "./usePush";

/** Bloco "Notificações no celular" (configurações e cartão do início). */
export function PushSettings({ userId, compact = false, onDone }: { userId: string; compact?: boolean; onDone?: () => void }) {
  const push = usePush(userId);

  if (push.support === "checking") return null;
  if (compact && (push.on || push.support === "unsupported")) return null;

  if (push.support === "ios-needs-install") {
    return (
      <div className="rounded-2xl border border-pink/20 bg-pink/5 p-4 text-sm">
        <p className="flex items-center gap-2 font-semibold">
          <BellRing className="size-4 text-pink" /> Notificações no iPhone
        </p>
        <p className="mt-1 text-muted">
          Primeiro instale o FARRA: no Safari, toque em <Share className="inline size-4 align-text-bottom" /> <b>Compartilhar</b> e depois em{" "}
          <b>Adicionar à Tela de Início</b>. Abra o FARRA pelo ícone novo e ative aqui.
        </p>
      </div>
    );
  }
  if (push.support === "unsupported") {
    return <p className="text-sm text-muted">Este navegador não recebe notificações no celular.</p>;
  }

  return (
    <div className={compact ? "flex items-center gap-4 rounded-[var(--radius-card)] border border-pink/20 bg-pink/5 p-4" : "flex flex-col gap-2"}>
      {compact ? (
        <span className="flex size-11 shrink-0 items-center justify-center rounded-full bg-pink/15 text-pink">
          <BellRing className="size-5" />
        </span>
      ) : null}
      <div className="flex flex-1 items-center justify-between gap-4">
        <span className="text-[15px] leading-tight">
          {compact ? <span className="block font-semibold">Receber avisos no celular</span> : "Notificações no celular"}
          {compact ? <span className="block text-sm text-muted">Pedido de ajuda, confirmações e ranking, mesmo com o app fechado.</span> : null}
        </span>
        <button
          type="button"
          role="switch"
          aria-checked={push.on}
          disabled={push.busy}
          onClick={async () => {
            if (push.on) await push.disable();
            else await push.enable();
            onDone?.();
          }}
          className={`relative h-7 w-12 shrink-0 rounded-full transition disabled:opacity-50 ${push.on ? "bg-pink" : "bg-line"}`}
        >
          <span className={`absolute top-0.5 size-6 rounded-full bg-white shadow transition-all ${push.on ? "left-[22px]" : "left-0.5"}`} />
        </button>
      </div>
      {push.denied ? (
        <p className="text-xs text-minus">As notificações estão bloqueadas. Libere em Ajustes do celular → Notificações → FARRA.</p>
      ) : null}
      {push.error ? <p className="text-xs text-minus">{push.error}</p> : null}
    </div>
  );
}
