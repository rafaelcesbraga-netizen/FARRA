"use client";

import { createClient } from "@/lib/supabase/client";
import { SHARE_STARTED_EVENT, shouldSend, type Point } from "@/lib/location";
import { MapPin } from "lucide-react";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";

type ActiveShare = { id: string; expires_at: string; viewer: { first_name: string | null; username: string } | null };

/**
 * Fica no app inteiro: se a pessoa está compartilhando a localização num pedido de ajuda,
 * envia a posição enquanto o FARRA estiver aberto e mostra uma faixa com o botão Parar.
 */
export function LocationSharer({ userId }: { userId: string }) {
  const supabase = useMemo(() => createClient(), []);
  const [shares, setShares] = useState<ActiveShare[]>([]);
  const [problem, setProblem] = useState("");
  const last = useRef<(Point & { at: number }) | null>(null);

  const fetchShares = useCallback(async () => {
    const { data } = await supabase
      .from("location_shares")
      .select("id, expires_at, viewer:profiles!location_shares_viewer_id_fkey(first_name, username)")
      .eq("sharer_id", userId)
      .is("stopped_at", null)
      .gt("expires_at", new Date().toISOString());
    return (data ?? []) as unknown as ActiveShare[];
  }, [supabase, userId]);
  const load = useCallback(() => fetchShares().then(setShares), [fetchShares]);

  useEffect(() => {
    fetchShares().then(setShares);
    const onStart = () => {
      last.current = null; // manda a primeira posição na hora
      load();
    };
    window.addEventListener(SHARE_STARTED_EVENT, onStart);
    const t = setInterval(load, 60_000); // some sozinho quando expira
    return () => {
      window.removeEventListener(SHARE_STARTED_EVENT, onStart);
      clearInterval(t);
    };
  }, [fetchShares, load]);

  const sharing = shares.length > 0;
  useEffect(() => {
    if (!sharing || !("geolocation" in navigator)) return;
    const watch = navigator.geolocation.watchPosition(
      async (pos) => {
        setProblem("");
        const p = { lat: pos.coords.latitude, lng: pos.coords.longitude };
        const now = Date.now();
        if (!shouldSend(last.current, p, now)) return;
        last.current = { ...p, at: now };
        const { data, error } = await supabase.rpc("update_my_location", { p_lat: p.lat, p_lng: p.lng, p_accuracy: Math.round(pos.coords.accuracy) });
        if (!error && data === 0) load(); // expirou ou foi parado
      },
      (err) =>
        setProblem(err.code === err.PERMISSION_DENIED ? "Libere a localização para o FARRA nas configurações do navegador." : "Não estou conseguindo pegar sua localização agora."),
      { enableHighAccuracy: true, maximumAge: 5_000, timeout: 30_000 },
    );
    return () => navigator.geolocation.clearWatch(watch);
  }, [sharing, supabase, load]);

  async function stop() {
    await supabase.rpc("stop_location_share", { p_share_id: null });
    setShares([]);
    last.current = null;
  }

  if (!sharing) return null;
  const noGeo = !("geolocation" in navigator);
  const names = shares.map((s) => s.viewer?.first_name || s.viewer?.username || "seu amigo").join(", ");
  return (
    <div className="fixed inset-x-0 bottom-[92px] z-[45] mx-auto flex max-w-md justify-center px-3 animate-fade" role="status">
      <div className="flex w-full items-center gap-3 rounded-2xl border border-pink/30 bg-bg-2/95 px-4 py-3 shadow-2xl backdrop-blur-lg">
        <span className="relative flex size-8 shrink-0 items-center justify-center rounded-full bg-pink/15 text-pink">
          <MapPin className="size-4" />
          <span className="absolute inset-0 animate-ping rounded-full bg-pink/20" />
        </span>
        <span className="min-w-0 flex-1 text-sm leading-tight">
          <span className="block truncate font-semibold">Enviando sua localização para {names}</span>
          <span className={`block text-xs ${problem || noGeo ? "text-minus" : "text-muted"}`}>{noGeo ? "Este navegador não envia localização." : problem || "Enquanto o FARRA estiver aberto na tela"}</span>
        </span>
        <button type="button" onClick={stop} className="shrink-0 rounded-full bg-card px-3 py-1.5 text-sm font-semibold text-pink transition active:scale-95">
          Parar
        </button>
      </div>
    </div>
  );
}
