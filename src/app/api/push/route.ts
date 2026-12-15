import { SUPABASE_KEY, SUPABASE_URL } from "@/lib/env";
import { notificationHref, notificationText } from "@/lib/notifications";
import { VAPID_PUBLIC_KEY } from "@/lib/push";
import { createClient } from "@supabase/supabase-js";
import { timingSafeEqual } from "node:crypto";
import webpush from "web-push";

/**
 * Chamado pelo banco (pg_net) a cada aviso novo de quem ativou as notificações.
 * Só aceita a chamada com a senha PUSH_SECRET combinada com o banco.
 */
type Body = {
  secret?: string;
  notification?: { id: string; type: string; payload: Record<string, unknown> };
  subscriptions?: { endpoint: string; keys: { p256dh: string; auth: string } }[];
};

function sameSecret(a: string, b: string) {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
}

export async function POST(request: Request) {
  const secret = process.env.PUSH_SECRET;
  const privateKey = process.env.VAPID_PRIVATE_KEY;
  if (!secret || !privateKey) return Response.json({ error: "push não configurado na Vercel" }, { status: 503 });

  const body = (await request.json().catch(() => null)) as Body | null;
  if (!body?.secret || !sameSecret(body.secret, secret)) return Response.json({ error: "não autorizado" }, { status: 401 });
  const n = body.notification;
  const subs = (body.subscriptions ?? []).slice(0, 20);
  if (!n || !subs.length) return Response.json({ sent: 0 });

  webpush.setVapidDetails("https://farra-omega.vercel.app", VAPID_PUBLIC_KEY, privateKey);
  const payload = JSON.stringify({
    title: "FARRA",
    body: notificationText(n),
    url: notificationHref(n) ?? "/notificacoes",
    tag: n.type === "help.requested" ? `ajuda-${n.id}` : n.type,
    urgent: n.type === "help.requested",
  });

  const dead: string[] = [];
  let sent = 0;
  await Promise.all(
    subs.map(async (s) => {
      try {
        await webpush.sendNotification(s, payload, { TTL: 60 * 60 * 6, urgency: n.type === "help.requested" ? "high" : "normal" });
        sent++;
      } catch (err) {
        const code = (err as { statusCode?: number }).statusCode;
        if (code === 404 || code === 410) dead.push(s.endpoint); // celular desinstalou ou trocou
      }
    }),
  );

  if (dead.length) {
    const supabase = createClient(SUPABASE_URL, SUPABASE_KEY, { auth: { persistSession: false } });
    await supabase.rpc("remove_dead_push_subscriptions", { p_secret: secret, p_endpoints: dead });
  }
  return Response.json({ sent, removed: dead.length });
}
