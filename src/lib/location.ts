/** Ajudantes da localização em tempo real (pedido de ajuda). */

export type Point = { lat: number; lng: number };

/** Distância em metros entre dois pontos (fórmula de haversine). */
export function distanceMeters(a: Point, b: Point) {
  const R = 6371000;
  const rad = (d: number) => (d * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

export const SEND_MIN_INTERVAL_MS = 10_000; // no máximo uma atualização a cada 10s
export const SEND_MIN_DISTANCE_M = 15; // ...se andou pelo menos 15 m
export const SEND_HEARTBEAT_MS = 60_000; // parado: manda de novo a cada 1 min (mostra que está "vivo")

/** Vale a pena enviar a posição nova? Economiza bateria e internet. */
export function shouldSend(last: (Point & { at: number }) | null, next: Point, now: number) {
  if (!last) return true;
  const elapsed = now - last.at;
  if (elapsed >= SEND_HEARTBEAT_MS) return true;
  return elapsed >= SEND_MIN_INTERVAL_MS && distanceMeters(last, next) >= SEND_MIN_DISTANCE_M;
}

export function mapsUrl(p: Point) {
  return `https://www.google.com/maps/search/?api=1&query=${p.lat.toFixed(6)},${p.lng.toFixed(6)}`;
}

export const SHARE_STARTED_EVENT = "farra:location-share-started";
