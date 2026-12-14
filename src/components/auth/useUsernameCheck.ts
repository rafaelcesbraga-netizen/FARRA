"use client";

import { createClient } from "@/lib/supabase/client";
import { normalizeUsername, USERNAME_RE } from "@/lib/validation";
import { useEffect, useState } from "react";

export type UsernameState = "idle" | "checking" | "available" | "taken" | "invalid";

/** Verifica (com atraso de 400 ms) se o nome de usuário está livre. */
export function useUsernameCheck(value: string, current?: string): UsernameState {
  const u = normalizeUsername(value);
  const needsCheck = Boolean(u) && u !== current && USERNAME_RE.test(u);
  const [result, setResult] = useState<{ username: string; free: boolean } | null>(null);

  useEffect(() => {
    if (!needsCheck) return;
    let cancelled = false;
    const t = setTimeout(async () => {
      const { data, error } = await createClient().rpc("username_available", { p_username: u });
      if (!cancelled && !error) setResult({ username: u, free: Boolean(data) });
    }, 400);
    return () => {
      cancelled = true;
      clearTimeout(t);
    };
  }, [u, needsCheck]);

  if (!u || u === current) return "idle";
  if (!USERNAME_RE.test(u)) return "invalid";
  if (result?.username !== u) return "checking";
  return result.free ? "available" : "taken";
}

export function usernameHint(state: UsernameState) {
  switch (state) {
    case "checking":
      return "Verificando…";
    case "available":
      return "✓ Disponível";
    case "taken":
      return "Já está em uso";
    case "invalid":
      return "3 a 20 caracteres: letras minúsculas, números, ponto ou _";
    default:
      return "Seu @ no FARRA. Dá para mudar depois.";
  }
}
