import type { Surprise } from "@/lib/types";

/** Segundos que faltam num desafio/dobro (pausado = tempo congelado). */
export function secondsLeft(s: Pick<Surprise, "status" | "deadline" | "remaining_s">, now: number): number {
  if (s.status === "paused") return Math.max(0, Math.round(Number(s.remaining_s ?? 0)));
  if (s.status !== "active" || !s.deadline) return 0;
  return Math.max(0, Math.ceil((new Date(s.deadline).getTime() - now) / 1000));
}

/** 754 -> "12:34" */
export function mmss(total: number): string {
  const t = Math.max(0, Math.floor(total));
  return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, "0")}`;
}

/** A surpresa que está valendo agora (no máximo uma por vez). */
export function liveSurprise<T extends Pick<Surprise, "status" | "deadline" | "remaining_s">>(list: T[], now: number): T | null {
  return list.find((s) => s.status === "paused" || (s.status === "active" && secondsLeft(s, now) > 0)) ?? null;
}

export const isChallengeRule = (activityKey: string) => activityKey.startsWith("desafio_");
