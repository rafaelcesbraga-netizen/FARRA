/**
 * Projeto Supabase do FARRA.
 * A chave "publishable" é pública por natureza (fica no navegador de qualquer forma);
 * quem protege os dados são as regras RLS do banco. NUNCA coloque a secret key aqui.
 * Para usar outro projeto, defina NEXT_PUBLIC_SUPABASE_URL / NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY no .env.local.
 */
const DEFAULT_URL = "https://lmzvsiawlgdckgsobgpk.supabase.co";
const DEFAULT_KEY = "sb_publishable_hSCZkHg205wZFFFa7Mo32g_JRjQGRnA";

export const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL || DEFAULT_URL;
export const SUPABASE_KEY =
  process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY || process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY || DEFAULT_KEY;

/** true quando há um projeto Supabase configurado */
export const isSupabaseConfigured = SUPABASE_URL.startsWith("http") && SUPABASE_KEY.length > 20;
