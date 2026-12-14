import type { GroupInvite, MemberRole } from "@/lib/types";

export const ROLE_LABEL: Record<MemberRole, string> = { owner: "Dono", admin: "Admin", member: "Membro" };

export function isAdminRole(role: MemberRole | null | undefined) {
  return role === "owner" || role === "admin";
}

export type InviteState = "active" | "revoked" | "expired" | "used_up";

export function inviteState(inv: Pick<GroupInvite, "revoked_at" | "expires_at" | "max_uses" | "uses">, now = Date.now()): InviteState {
  if (inv.revoked_at) return "revoked";
  if (new Date(inv.expires_at).getTime() < now) return "expired";
  if (inv.max_uses != null && inv.uses >= inv.max_uses) return "used_up";
  return "active";
}

/** Código digitado pelo usuário: aceita link inteiro, espaços e minúsculas. */
export function parseInviteCode(input: string): string {
  const t = input.trim();
  const fromUrl = t.match(/convite\/([A-Za-z0-9]+)/);
  return (fromUrl ? fromUrl[1] : t).replace(/[^A-Za-z0-9]/g, "").toUpperCase().slice(0, 16);
}

export function inviteUrl(origin: string, code: string) {
  return `${origin.replace(/\/$/, "")}/convite/${code}`;
}

export function expiresLabel(iso: string, now = Date.now()) {
  const days = Math.round((new Date(iso).getTime() - now) / 86400000);
  if (days <= 0) {
    const hours = Math.max(0, Math.round((new Date(iso).getTime() - now) / 3600000));
    return hours <= 0 ? "expirado" : `expira em ${hours} h`;
  }
  return `expira em ${days} ${days === 1 ? "dia" : "dias"}`;
}

export function daysFromNow(days: number) {
  return new Date(Date.now() + days * 86400000).toISOString();
}
