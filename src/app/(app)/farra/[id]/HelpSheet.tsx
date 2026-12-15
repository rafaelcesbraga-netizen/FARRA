"use client";

import { Avatar } from "@/components/ui/Avatar";
import { friendlyError } from "@/lib/errors";
import { SHARE_STARTED_EVENT } from "@/lib/location";
import { createClient } from "@/lib/supabase/client";
import type { MiniProfile } from "@/lib/types";
import { MapPin } from "lucide-react";
import { useState } from "react";
import { Sheet } from "./Sheet";

/**
 * Pedido de ajuda discreto: avisa só o amigo escolhido. Não aparece no feed nem tira pontos.
 * Opcionalmente manda a localização em tempo real só para esse amigo.
 */
export function HelpSheet({ eventId, friends, onClose, onSent }: { eventId: string; friends: MiniProfile[]; onClose: () => void; onSent: (name: string) => void }) {
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState("");
  const [shareLocation, setShareLocation] = useState(true);

  async function call(f: MiniProfile) {
    const n = f.first_name || f.username;
    const supabase = createClient();
    setBusy(f.id);
    setError("");
    let shared = false;
    if (shareLocation) {
      // pede a permissão já no toque (o iPhone exige que venha de um toque)
      if ("geolocation" in navigator)
        navigator.geolocation.getCurrentPosition(
          (pos) =>
            supabase.rpc("update_my_location", { p_lat: pos.coords.latitude, p_lng: pos.coords.longitude, p_accuracy: Math.round(pos.coords.accuracy) }),
          () => undefined,
          { enableHighAccuracy: true, timeout: 20_000 },
        );
      const { error: shareErr } = await supabase.rpc("start_location_share", { p_event_id: eventId, p_viewer_id: f.id });
      shared = !shareErr;
    }
    const { error } = await supabase.rpc("ask_for_help", { p_event_id: eventId, p_friend_id: f.id });
    setBusy(null);
    if (error) return setError(friendlyError(error));
    if (shared) window.dispatchEvent(new Event(SHARE_STARTED_EVENT));
    if ("vibrate" in navigator) navigator.vibrate?.([30, 60, 30]);
    onSent(n);
  }

  return (
    <Sheet title="Chamar um amigo" onClose={onClose}>
      <p className="mb-4 text-sm text-muted">Só a pessoa escolhida recebe o aviso. Ninguém mais fica sabendo. Em emergência, ligue 192 (SAMU).</p>

      <button
        type="button"
        role="switch"
        aria-checked={shareLocation}
        onClick={() => setShareLocation(!shareLocation)}
        className={`mb-4 flex w-full items-center gap-3 rounded-2xl border px-3 py-3 text-left transition ${shareLocation ? "border-pink/50 bg-pink/5" : "border-line bg-card"}`}
      >
        <MapPin className={`size-5 shrink-0 ${shareLocation ? "text-pink" : "text-muted"}`} />
        <span className="flex-1 text-sm leading-tight">
          <span className="block font-semibold">Mandar minha localização ao vivo</span>
          <span className="block text-xs text-muted">Só o amigo escolhido vê, enquanto o FARRA estiver aberto na sua tela. Para sozinho em 2 horas.</span>
        </span>
        <span className={`relative h-6 w-11 shrink-0 rounded-full transition ${shareLocation ? "bg-pink" : "bg-white/15"}`}>
          <span className={`absolute top-0.5 size-5 rounded-full bg-white transition-all ${shareLocation ? "left-[22px]" : "left-0.5"}`} />
        </span>
      </button>

      {friends.length ? (
        <ul className="flex flex-col gap-2">
          {friends.map((f) => {
            const n = f.first_name || f.username;
            return (
              <li key={f.id}>
                <button type="button" disabled={busy !== null} onClick={() => call(f)} className="flex w-full items-center gap-3 rounded-2xl bg-card px-3 py-3 text-left transition active:scale-[0.98]">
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
