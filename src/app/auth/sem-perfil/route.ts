import { createClient } from "@/lib/supabase/server";
import { NextResponse, type NextRequest } from "next/server";

/**
 * Usado quando a pessoa tem login válido mas o perfil dela não existe no banco.
 * Sai da sessão para quebrar o vai-e-volta entre /entrar e /inicio.
 */
export async function GET(request: NextRequest) {
  const supabase = await createClient();
  await supabase.auth.signOut();
  const motivo = request.nextUrl.searchParams.get("motivo") === "acesso" ? "acesso" : "perfil";
  return NextResponse.redirect(new URL(`/entrar?erro=${motivo}`, request.url), { status: 303 });
}
