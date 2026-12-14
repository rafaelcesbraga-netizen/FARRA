"use client";

import { Avatar } from "@/components/ui/Avatar";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import type { Activity, EventRule, MiniProfile } from "@/lib/types";
import { useState } from "react";

type Decision = "confirmed" | "rejected" | "disputed";

export function ConfirmList({
  items,
  ruleById,
  personById,
  onDone,
}: {
  items: Activity[];
  ruleById: Map<string, EventRule>;
  personById: Map<string, MiniProfile>;
  onDone: (msg: string, ok: boolean) => void;
}) {
  const [busy, setBusy] = useState<string | null>(null);
  if (!items.length) return null;

  async function decide(a: Activity, d: Decision) {
    setBusy(a.id);
    const { error } = await createClient().rpc("confirm_activity", { p_activity_id: a.id, p_decision: d });
    setBusy(null);
    if (error) return onDone(friendlyError(error), false);
    onDone(d === "confirmed" ? "Confirmado! Pontos liberados." : d === "rejected" ? "Recusado." : "Contestado. Um admin decide.", d === "confirmed");
  }

  return (
    <section className="mx-4 mt-6 rounded-[var(--radius-card)] border border-pink/30 bg-pink/5 p-4">
      <h2 className="mb-1 font-bold">Confirme para seus amigos</h2>
      <p className="mb-3 text-xs text-muted">Só confirme o que você viu. Ninguém pode confirmar o próprio registro.</p>
      <ul className="flex flex-col gap-3">
        {items.map((a) => {
          const p = personById.get(a.user_id);
          const n = p ? p.first_name || p.username : "Alguém";
          return (
            <li key={a.id} className="rounded-2xl bg-card p-3">
              <div className="flex items-center gap-3">
                <Avatar path={p?.avatar_path} name={n} size={36} />
                <p className="min-w-0 flex-1 text-sm">
                  <span className="font-semibold">{n}</span> registrou <span className="font-semibold">{ruleById.get(a.rule_id)?.label ?? "uma atividade"}</span>
                  {a.note ? <span className="block text-xs text-muted">“{a.note}”</span> : null}
                </p>
              </div>
              <div className="mt-3 grid grid-cols-3 gap-2">
                <button type="button" disabled={busy === a.id} onClick={() => decide(a, "confirmed")} className="rounded-full bg-plus/15 py-2 text-sm font-semibold text-plus">
                  Confirmar
                </button>
                <button type="button" disabled={busy === a.id} onClick={() => decide(a, "rejected")} className="rounded-full bg-bg-2 py-2 text-sm text-muted">
                  Recusar
                </button>
                <button type="button" disabled={busy === a.id} onClick={() => decide(a, "disputed")} className="rounded-full bg-bg-2 py-2 text-sm text-muted">
                  Contestar
                </button>
              </div>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
