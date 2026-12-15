"use client";

import "leaflet/dist/leaflet.css";
import { ButtonLink } from "@/components/ui/Button";
import { mapsUrl } from "@/lib/location";
import { timeAgo } from "@/lib/notifications";
import { createClient } from "@/lib/supabase/client";
import type { Circle, CircleMarker, Map as LeafletMap } from "leaflet";
import { Navigation, Phone } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";

export type Share = {
  id: string;
  event_id: string;
  sharer_id: string;
  viewer_id: string;
  lat: number | null;
  lng: number | null;
  accuracy_m: number | null;
  located_at: string | null;
  expires_at: string;
  stopped_at: string | null;
};

/** Mapa que acompanha a localização do amigo em tempo real. */
export function LiveMap({ initial, name, isSharer }: { initial: Share; name: string; isSharer: boolean }) {
  const supabase = useMemo(() => createClient(), []);
  const [share, setShare] = useState(initial);
  const [now, setNow] = useState(() => Date.now());
  const box = useRef<HTMLDivElement>(null);
  const map = useRef<{ map: LeafletMap; dot: CircleMarker; ring: Circle } | null>(null);
  const hasPoint = share.lat !== null && share.lng !== null;
  const ended = Boolean(share.stopped_at) || new Date(share.expires_at).getTime() <= now;

  // tempo real + conferência a cada 20s (caso a conexão em tempo real caia)
  useEffect(() => {
    const reload = async () => {
      const { data } = await supabase
        .from("location_shares")
        .select("id, event_id, sharer_id, viewer_id, lat, lng, accuracy_m, located_at, expires_at, stopped_at")
        .eq("id", initial.id)
        .maybeSingle<Share>();
      if (data) setShare(data);
    };
    const channel = supabase
      .channel(`localizacao:${initial.id}`)
      .on("postgres_changes", { event: "UPDATE", schema: "public", table: "location_shares", filter: `id=eq.${initial.id}` }, (p) =>
        setShare((s) => ({ ...s, ...(p.new as Share) })),
      )
      .subscribe();
    const poll = setInterval(reload, 20_000);
    const tick = setInterval(() => setNow(Date.now()), 5_000);
    return () => {
      supabase.removeChannel(channel);
      clearInterval(poll);
      clearInterval(tick);
    };
  }, [supabase, initial.id]);

  // cria o mapa na primeira posição e move o ponto nas próximas
  useEffect(() => {
    if (!hasPoint || !box.current) return;
    const pos: [number, number] = [share.lat!, share.lng!];
    const radius = Math.max(share.accuracy_m ?? 0, 5);
    if (map.current) {
      map.current.dot.setLatLng(pos);
      map.current.ring.setLatLng(pos).setRadius(radius);
      map.current.map.panTo(pos, { animate: true });
      return;
    }
    let cancelled = false;
    import("leaflet").then(({ default: L }) => {
      if (cancelled || !box.current || map.current) return;
      const m = L.map(box.current, { zoomControl: false }).setView(pos, 16);
      L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
        maxZoom: 19,
        attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>',
      }).addTo(m);
      const ring = L.circle(pos, { radius, color: "#FF7EB6", weight: 1, fillOpacity: 0.12 }).addTo(m);
      const dot = L.circleMarker(pos, { radius: 9, color: "#ffffff", weight: 3, fillColor: "#FF7EB6", fillOpacity: 1 }).addTo(m);
      map.current = { map: m, dot, ring };
    });
    return () => {
      cancelled = true;
    };
  }, [hasPoint, share.lat, share.lng, share.accuracy_m]);

  // desmonta o mapa ao sair da tela
  useEffect(
    () => () => {
      map.current?.map.remove();
      map.current = null;
    },
    [],
  );

  async function stop() {
    await supabase.rpc("stop_location_share", { p_share_id: share.id });
    setShare((s) => ({ ...s, stopped_at: new Date().toISOString() }));
  }

  const updated = share.located_at ? timeAgo(share.located_at, now) : null;
  const stale = share.located_at ? now - new Date(share.located_at).getTime() > 3 * 60_000 : false;

  return (
    <div className="flex flex-col gap-4 px-4">
      <div className="relative h-[55dvh] overflow-hidden rounded-[var(--radius-card)] border border-white/5 bg-card">
        <div ref={box} className="absolute inset-0 z-0" />
        {!hasPoint ? (
          <div className="absolute inset-0 flex flex-col items-center justify-center gap-2 p-6 text-center">
            <span className="size-3 animate-ping rounded-full bg-pink" />
            <p className="font-semibold">{ended ? `${name} parou de compartilhar` : `Esperando a localização de ${name}…`}</p>
            {!ended ? <p className="text-sm text-muted">Aparece assim que o celular liberar a localização.</p> : null}
          </div>
        ) : null}
      </div>

      {hasPoint ? (
        <p className={`text-sm ${ended || stale ? "text-gold" : "text-muted"}`}>
          {ended
            ? `${isSharer ? "Você parou" : `${name} parou`} de compartilhar. Este é o último ponto, de ${updated === "agora" ? "agora há pouco" : `há ${updated}`}.`
            : stale
              ? `Último ponto de há ${updated}. ${isSharer ? "Deixe o FARRA aberto para continuar enviando." : `O FARRA de ${name} pode estar fechado ou com a tela bloqueada.`}`
              : `Ao vivo · atualizado ${updated === "agora" ? "agora" : `há ${updated}`}`}
        </p>
      ) : null}

      {hasPoint ? (
        <ButtonLink href={mapsUrl({ lat: share.lat!, lng: share.lng! })}>
          <Navigation className="size-5" /> Abrir no Google Maps
        </ButtonLink>
      ) : null}
      <ButtonLink href="tel:192" variant="secondary">
        <Phone className="size-5" /> Emergência: ligar 192 (SAMU)
      </ButtonLink>
      {!ended ? (
        <button type="button" onClick={stop} className="py-2 text-sm text-muted underline-offset-4 hover:underline">
          {isSharer ? "Parar de compartilhar" : "Encerrar acompanhamento"}
        </button>
      ) : null}
    </div>
  );
}
