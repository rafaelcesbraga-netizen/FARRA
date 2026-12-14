export const EVENT_TYPES = [
  { value: "festa", label: "Festa" },
  { value: "resenha", label: "Resenha" },
  { value: "balada", label: "Balada" },
  { value: "aniversario", label: "Aniversário" },
  { value: "churrasco", label: "Churrasco" },
  { value: "viagem", label: "Viagem" },
  { value: "festival", label: "Festival" },
  { value: "carnaval", label: "Carnaval" },
  { value: "reveillon", label: "Réveillon" },
  { value: "outro", label: "Outro" },
] as const;

export type EventType = (typeof EVENT_TYPES)[number]["value"];

export function eventTypeLabel(v: string) {
  return EVENT_TYPES.find((t) => t.value === v)?.label ?? "Farra";
}

/** "2 h 05 min" a partir do início (ou até o fim). */
export function durationLabel(startIso: string, endIso: string | null, now = Date.now()) {
  const end = endIso ? new Date(endIso).getTime() : now;
  const mins = Math.max(0, Math.floor((end - new Date(startIso).getTime()) / 60000));
  if (mins < 60) return `${mins} min`;
  const h = Math.floor(mins / 60);
  if (h >= 48) return `${Math.floor(h / 24)} dias`;
  return `${h}h${String(mins % 60).padStart(2, "0")}`;
}

/** Valor para <input type="datetime-local"> no fuso do aparelho. */
export function toLocalInput(d: Date) {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

export function fmtPoints(n: number, signed = false) {
  const s = new Intl.NumberFormat("pt-BR", { maximumFractionDigits: 1 }).format(n);
  return signed && n > 0 ? `+${s}` : s;
}

export const ACTIVITY_STATUS_LABEL: Record<string, string> = {
  valid: "Valendo",
  pending: "Aguardando confirmação",
  confirmed: "Confirmado",
  rejected: "Recusado",
  disputed: "Contestado",
  cancelled: "Desfeito",
};

export const PERIODS = [
  { value: "geral", label: "Geral" },
  { value: "mes", label: "Mês" },
  { value: "semana", label: "Semana" },
  { value: "ano", label: "Ano" },
] as const;

/** Início do período no horário de Brasília (UTC-3, sem horário de verão). */
export function periodStart(period: string, now = new Date()): string | null {
  const br = new Date(now.getTime() - 3 * 3600000); // "relógio" de Brasília em campos UTC
  const y = br.getUTCFullYear();
  const m = br.getUTCMonth();
  const d = br.getUTCDate();
  const iso = (yy: number, mm: number, dd: number) => new Date(Date.UTC(yy, mm, dd, 3, 0, 0)).toISOString();
  if (period === "mes") return iso(y, m, 1);
  if (period === "ano") return iso(y, 0, 1);
  if (period === "semana") {
    const dow = (br.getUTCDay() + 6) % 7; // segunda = 0
    return iso(y, m, d - dow);
  }
  return null;
}
