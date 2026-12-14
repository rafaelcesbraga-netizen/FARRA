"use client";

import { Avatar } from "@/components/ui/Avatar";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import type { MiniProfile } from "@/lib/types";
import { useState } from "react";
import { Sheet } from "./Sheet";

/** Pedido de ajuda discreto: avisa só o amigo escolhido. Não aparece no feed nem tira pontos. */
export function HelpSheet({ eventId, friends, onClose, onSent }: { eventId: string; friends: MiniProfile[]; onClose: () => void; onSent: (name: string) => void }) {
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState("");
  return (
    <Sheet title="Chamar um amigo" onClose={onClose}>
      <p className="mb-4 text-sm text-muted">Só a pessoa escolhida recebe o aviso. Ninguém mais fica sabendo. Em emergência, ligue 192 (SAMU).</p>
      {friends.length ? (
        <ul className="flex flex-col gap-2">
          {friends.map((f) => {
            const n = f.first_name || f.username;
            return (
              <li key={f.id}>
                <button
                  type="button"
                  disabled={busy !== null}
                  onClick={async () => {
                    setBusy(f.id);
                    const { error } = await createClient().rpc("ask_for_help", { p_event_id: eventId, p_friend_id: f.id });
                    setBusy(null);
                    if (error) return setError(friendlyError(error));
                    if ("vibrate" in navigator) navigator.vibrate?.([30, 60, 30]);
                    onSent(n);
                  }}
                  className="flex w-full items-center gap-3 rounded-2xl bg-card px-3 py-3 text-left"
                >
                  <Avatar path={f.avatar_path} name={n} size={40} />
                  <span className="flex-1 font-medium">{n}</span>
                  <span className="text-sm text-pink">{busy === f.id ? "Avisando…" : "Chamar"}</span>
                </button>
              </li>
            );
          })}
        </ul>
      ) : (
        <p className="text-sm">Ninguém mais entrou nesta farra ainda. Se precisar, ligue 192.</p>
      )}
      {error ? <p className="mt-3 text-sm text-minus">{error}</p> : null}
    </Sheet>
  );
}
