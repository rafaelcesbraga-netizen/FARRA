"use client";

import { Avatar } from "@/components/ui/Avatar";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import type { Activity, EventRule, MiniProfile, Surprise } from "@/lib/types";
import { useState } from "react";

type Decision = "confirmed" | "rejected";

export function ConfirmList({
  items,
  ruleById,
  surpriseById,
  personById,
  me,
  onDone,
}: {
  items: Activity[];
  ruleById: Map<string, EventRule>;
  surpriseById: Map<string, Surprise>;
  personById: Map<string, MiniProfile>;
  me: string;
  onDone: (msg: string, ok: boolean, id?: string) => void;
}) {
  const [busy, setBusy] = useState<string | null>(null);
  if (!items.length) return null;

  async function decide(a: Activity, d: Decision) {
    setBusy(a.id);
    const { data, error } = await createClient().rpc("confirm_activity", { p_activity_id: a.id, p_decision: d });
    setBusy(null);
    if (error) return onDone(friendlyError(error), false);
    const status = (data as Activity | null)?.status;
    onDone(
      d === "confirmed"
        ? "Confirmado! Pontos liberados."
        : status === "pending"
          ? "Negação registrada. Se mais alguém negar, não vale."
          : "Negado. Esse registro não vale.",
      d === "confirmed",
      a.id,
    );
  }

  return (
    <section className="mx-4 mt-6 rounded-[var(--radius-card)] border border-pink/30 bg-pink/5 p-4">
      <h2 className="mb-1 font-bold">Confirme para seus amigos</h2>
      <p className="mb-3 text-xs text-muted">Só confirme o que você viu. 1 confirmação já vale; para negar, precisa de 2 pessoas.</p>
      <ul className="flex flex-col gap-3">
        {items.map((a) => {
          const p = personById.get(a.user_id);
          const n = p ? p.first_name || p.username : "Alguém";
          return (
            <li key={a.id} className="rounded-2xl bg-card p-3">
              <div className="flex items-center gap-3">
                <Avatar path={p?.avatar_path} name={n} size={36} />
                <p className="min-w-0 flex-1 text-sm">
                  {a.reported_by ? (
                    <>
                      <span className="font-semibold">{personById.get(a.reported_by)?.first_name || "Alguém"}</span> denunciou{" "}
                      <span className="font-semibold">{a.user_id === me ? "você" : n}</span>: <span className="font-semibold">{a.note ?? ruleById.get(a.rule_id)?.label}</span>
                    </>
                  ) : (
                    <>
                      <span className="font-semibold">{n}</span> {surpriseById.get(a.surprise_id ?? "")?.kind === "challenge" ? "diz que cumpriu o desafio" : "registrou"}{" "}
                      <span className="font-semibold">
                        {surpriseById.get(a.surprise_id ?? "")?.kind === "challenge" ? surpriseById.get(a.surprise_id!)!.title : (ruleById.get(a.rule_id)?.label ?? "uma atividade")}
                      </span>
                      {Number(a.bonus_multiplier ?? 1) > 1 ? <span className="ml-1 font-semibold text-pink">em dobro</span> : null}
                      {a.note ? <span className="block text-xs text-muted">“{a.note}”</span> : null}
                    </>
                  )}
                </p>
              </div>
              <div className="mt-3 grid grid-cols-2 gap-2">
                {a.user_id === me ? (
                  <span className="flex items-center justify-center text-xs text-muted">Contra você: só dá para negar</span>
                ) : (
                  <button type="button" disabled={busy === a.id} onClick={() => decide(a, "confirmed")} className="rounded-full bg-plus/15 py-2 text-sm font-semibold text-plus">
                    Confirmar
                  </button>
                )}
                <button type="button" disabled={busy === a.id} onClick={() => decide(a, "rejected")} className="rounded-full bg-bg-2 py-2 text-sm text-muted">
                  Negar
                </button>
              </div>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
