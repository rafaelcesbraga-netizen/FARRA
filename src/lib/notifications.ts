import type { Notification } from "@/lib/types";

/** Texto da notificação. Discreto: nunca descreve o acontecimento em si. */
export function notificationText(n: Pick<Notification, "type" | "payload">): string {
  const p = n.payload ?? {};
  const s = (k: string) => (typeof p[k] === "string" ? (p[k] as string) : "");
  switch (n.type) {
    case "event.started":
      return s("event_name") ? `Uma farra começou: ${s("event_name")}` : "Uma farra começou no seu grupo";
    case "confirmation.requested":
      return "Um amigo pediu sua confirmação";
    case "confirmation.confirmed":
      return "Confirmaram seu registro. Pontos adicionados!";
    case "confirmation.rejected":
      return "Seu registro não foi confirmado";
    case "confirmation.disputed":
      return "Seu registro foi contestado";
    case "confirmation.resolved":
      return p.accepted ? "Um admin validou seu registro" : "Um admin recusou seu registro";
    case "help.requested":
      return s("from_name") ? `${s("from_name")} precisa de você agora` : "Um amigo precisa de você agora";
    case "invite.received":
      return s("group_name") ? `Você foi convidado para ${s("group_name")}` : "Você recebeu um convite";
    case "ranking.overtaken":
      return "Você foi ultrapassado no ranking";
    case "ranking.leader":
      return "Você assumiu a liderança!";
    case "photo.removal_requested":
      return "Alguém pediu para você tirar uma foto do álbum";
    case "photo.new":
      return "Uma nova foto foi publicada";
    case "achievement.unlocked":
      return s("name") ? `Conquista desbloqueada: ${s("name")}` : "Você desbloqueou uma conquista";
    default:
      return "Novidade no FARRA";
  }
}

export function timeAgo(iso: string, now = Date.now()): string {
  const diff = Math.max(0, now - new Date(iso).getTime()) / 1000;
  if (diff < 60) return "agora";
  if (diff < 3600) return `${Math.floor(diff / 60)} min`;
  if (diff < 86400) return `${Math.floor(diff / 3600)} h`;
  if (diff < 86400 * 7) return `${Math.floor(diff / 86400)} d`;
  return new Date(iso).toLocaleDateString("pt-BR", { day: "2-digit", month: "short", timeZone: "America/Sao_Paulo" });
}

/** Para onde a notificação leva quando tocada. */
export function notificationHref(n: Pick<Notification, "type" | "payload">): string | null {
  const p = n.payload ?? {};
  if (n.type === "invite.received" && typeof p.code === "string") return `/convite/${p.code}`;
  if (n.type === "help.requested" && typeof p.share_id === "string") return `/localizacao/${p.share_id}`;
  if (typeof p.event_id === "string") return `/farra/${p.event_id}`;
  if (typeof p.group_id === "string") return `/grupos/${p.group_id}`;
  return null;
}
