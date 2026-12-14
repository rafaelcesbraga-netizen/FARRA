import "server-only";
import { headers } from "next/headers";
import { redirect } from "next/navigation";
import { cache } from "react";
import { createClient } from "@/lib/supabase/server";
import type { HomeStats, Profile } from "@/lib/types";

/** Usuário logado + perfil. Redireciona para /entrar se não houver sessão. */
export const getMe = cache(async () => {
  const supabase = await createClient();
  const { data } = await supabase.auth.getClaims();
  const userId = data?.claims?.sub;
  if (!userId) redirect("/entrar");
  const { data: profile, error } = await supabase.from("profiles").select("*").eq("id", userId).single<Profile>();
  // Login válido sem perfil: mandar para /entrar criaria um loop (o proxy devolve para /inicio).
  // 42501 = o banco negou acesso à tabela (falta rodar supabase/liberar_acesso.sql).
  if (!profile) {
    if (error) console.error("FARRA getMe: erro ao ler perfil", error.code, error.message);
    redirect(`/auth/sem-perfil?motivo=${error?.code === "42501" ? "acesso" : "perfil"}`);
  }
  return { supabase, userId, email: (data.claims.email as string | undefined) ?? "", profile };
});

export const getHomeStats = cache(async (): Promise<HomeStats | null> => {
  const { supabase } = await getMe();
  const { data, error } = await supabase.rpc("my_home_stats");
  if (error) return null;
  return data as HomeStats;
});

export const getUnreadCount = cache(async () => {
  const { supabase, userId } = await getMe();
  const { count } = await supabase
    .from("notifications")
    .select("id", { count: "exact", head: true })
    .eq("user_id", userId)
    .is("read_at", null);
  return count ?? 0;
});

export const getMyGroupsCount = cache(async () => {
  const { supabase, userId } = await getMe();
  const { count } = await supabase.from("group_members").select("group_id", { count: "exact", head: true }).eq("user_id", userId);
  return count ?? 0;
});

export function displayName(p: Pick<Profile, "first_name" | "last_name" | "username">) {
  return [p.first_name, p.last_name].filter(Boolean).join(" ") || p.username;
}

/** Endereço público do app (para links de convite). */
export async function getOrigin() {
  if (process.env.NEXT_PUBLIC_SITE_URL && !process.env.NEXT_PUBLIC_SITE_URL.includes("localhost")) {
    return process.env.NEXT_PUBLIC_SITE_URL.replace(/\/$/, "");
  }
  const h = await headers();
  const host = h.get("x-forwarded-host") ?? h.get("host") ?? "localhost:3000";
  const proto = h.get("x-forwarded-proto") ?? (host.startsWith("localhost") ? "http" : "https");
  return `${proto}://${host}`;
}

/** Preferências que mudam o app inteiro (ex.: reduzir animações). */
export const getPrefs = cache(async () => {
  const { supabase, userId } = await getMe();
  const { data } = await supabase.from("user_preferences").select("haptics, reduce_motion").eq("user_id", userId).maybeSingle<{ haptics: boolean; reduce_motion: boolean }>();
  return { haptics: data?.haptics ?? true, reduceMotion: data?.reduce_motion ?? false };
});
