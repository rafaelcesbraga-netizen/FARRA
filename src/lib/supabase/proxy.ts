import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { isSupabaseConfigured, SUPABASE_KEY, SUPABASE_URL } from "@/lib/env";

/** Rotas que exigem login */
const PROTECTED = ["/inicio", "/grupos", "/nova-farra", "/ranking", "/perfil", "/configuracoes", "/notificacoes", "/completar-perfil", "/convite", "/farra", "/localizacao"];
/** Rotas só para quem NÃO está logado */
const GUEST_ONLY = ["/", "/entrar", "/criar-conta"];

export async function updateSession(request: NextRequest) {
  if (!isSupabaseConfigured) return NextResponse.next({ request });

  let response = NextResponse.next({ request });

  const supabase = createServerClient(SUPABASE_URL, SUPABASE_KEY, {
    cookies: {
      getAll() {
        return request.cookies.getAll();
      },
      setAll(cookiesToSet, headers) {
        cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
        response = NextResponse.next({ request });
        cookiesToSet.forEach(({ name, value, options }) => response.cookies.set(name, value, options));
        Object.entries(headers ?? {}).forEach(([k, v]) => response.headers.set(k, v));
      },
    },
  });

  // Renova a sessão (não coloque código entre a criação do cliente e esta linha)
  const { data } = await supabase.auth.getClaims();
  const loggedIn = Boolean(data?.claims?.sub);
  const path = request.nextUrl.pathname;

  const redirectTo = (to: string) => {
    const url = request.nextUrl.clone();
    url.pathname = to;
    url.search = to === "/entrar" ? `?next=${encodeURIComponent(path)}` : "";
    const r = NextResponse.redirect(url);
    response.cookies.getAll().forEach((c) => r.cookies.set(c));
    return r;
  };

  if (!loggedIn && PROTECTED.some((p) => path === p || path.startsWith(p + "/"))) {
    return redirectTo("/entrar");
  }
  if (loggedIn && GUEST_ONLY.includes(path)) {
    return redirectTo("/inicio");
  }
  return response;
}
