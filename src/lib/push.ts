/** Notificações no celular (Web Push). A chave pública pode ficar no código; a privada fica só na Vercel. */
export const VAPID_PUBLIC_KEY = "BK39nX0BGtOb8jlBqniB7Thi705-a5gUcOsmV3aj2T0N4ZAyJpT_EVwoozngoF0dJi_MAfKh6gRAIMInUyzkJbk";

/** Converte a chave (base64 de URL) no formato que o navegador pede. */
export function urlBase64ToUint8Array(base64: string) {
  const padding = "=".repeat((4 - (base64.length % 4)) % 4);
  const raw = atob((base64 + padding).replace(/-/g, "+").replace(/_/g, "/"));
  const out = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
  return out;
}

export type PushSupport = "ok" | "ios-needs-install" | "unsupported";

/** O iPhone só aceita notificações com o FARRA adicionado à Tela de Início. */
export function pushSupport(env: { ua: string; standalone: boolean; hasPush: boolean; hasSW: boolean }): PushSupport {
  const ios = /iPhone|iPad|iPod/i.test(env.ua);
  if (ios && !env.standalone) return "ios-needs-install";
  if (!env.hasPush || !env.hasSW) return "unsupported";
  return "ok";
}
