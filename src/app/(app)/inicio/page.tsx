import { EmptyState } from "@/components/ui/EmptyState";
import { Avatar } from "@/components/ui/Avatar";
import { Logo } from "@/components/ui/Logo";
import { ButtonLink } from "@/components/ui/Button";
import { displayName, getHomeStats, getMe, getMyGroupsCount, getUnreadCount } from "@/lib/data";
import { Bell, Camera, Flame, Sparkles, Users } from "lucide-react";
import type { Metadata } from "next";
import Link from "next/link";

export const metadata: Metadata = { title: "Início" };

function fmtPoints(n: number) {
  return new Intl.NumberFormat("pt-BR", { maximumFractionDigits: 1 }).format(n);
}

export default async function Home() {
  // encerra farras que passaram do horário antes de mostrar "farra ao vivo"
  const { supabase } = await getMe();
  await supabase.rpc("close_expired_events");
  const [{ profile }, stats, unread, groupsCount] = await Promise.all([getMe(), getHomeStats(), getUnreadCount(), getMyGroupsCount()]);
  const name = displayName(profile);

  return (
    <>
      <header className="flex h-16 items-center justify-between px-4">
        <Logo size="sm" />
        <div className="flex items-center gap-2">
          <Link href="/notificacoes" aria-label={`Notificações${unread ? ` (${unread} novas)` : ""}`} className="relative flex size-10 items-center justify-center rounded-full text-muted hover:text-text">
            <Bell className="size-6" />
            {unread ? (
              <span className="absolute right-1 top-1 flex min-w-4 items-center justify-center rounded-full bg-pink-strong px-1 text-[10px] font-bold text-bg">
                {unread > 9 ? "9+" : unread}
              </span>
            ) : null}
          </Link>
          <Link href="/perfil" aria-label="Meu perfil">
            <Avatar path={profile.avatar_path} name={name} size={36} />
          </Link>
        </div>
      </header>

      <main className="flex flex-col gap-6 px-4 animate-rise">
        <section>
          <p className="text-muted">E aí,</p>
          <h1 className="text-3xl font-bold">{profile.first_name || profile.username}</h1>
        </section>

        <section className="relative overflow-hidden rounded-[var(--radius-card)] border border-white/5 bg-card p-5">
          <div className="pointer-events-none absolute -right-16 -top-16 size-48 rounded-full bg-pink/10 blur-3xl" />
          <p className="text-sm text-muted">Sua pontuação</p>
          <p className="mt-1 text-5xl font-extrabold tabular-nums" style={{ color: "var(--accent)" }}>
            {stats ? fmtPoints(Number(stats.total_points)) : "—"}
          </p>
          <dl className="mt-5 grid grid-cols-4 gap-2 text-center">
            <Stat label="Geral" value={stats?.position_all ? `${stats.position_all}º` : "—"} />
            <Stat label="No mês" value={stats?.position_month ? `${stats.position_month}º` : "—"} />
            <Stat label="Farras" value={String(stats?.events_count ?? 0)} />
            <Stat label="Sequência" value={String(stats?.weekend_streak ?? 0)} icon={<Flame className="size-3.5 text-pink-strong" />} />
          </dl>
          {!stats ? <p className="mt-4 text-xs text-minus">Não foi possível carregar seus números agora.</p> : null}
        </section>

        <ButtonLink href={stats?.active_event_id ? `/farra/${stats.active_event_id}` : "/nova-farra"} className="h-16 text-lg tracking-wide">
          <Sparkles className="size-5" />
          {stats?.active_event_id ? "VOLTAR PARA A FARRA" : "COMEÇAR A NOITE"}
        </ButtonLink>

        {!profile.avatar_path ? (
          <Link href="/perfil/editar" className="flex items-center gap-4 rounded-[var(--radius-card)] border border-pink/20 bg-pink/5 p-4">
            <span className="flex size-11 items-center justify-center rounded-full bg-pink/15 text-pink">
              <Camera className="size-5" />
            </span>
            <span className="flex-1">
              <span className="block font-semibold">Coloque sua foto</span>
              <span className="block text-sm text-muted">Seus amigos te acham mais fácil no ranking.</span>
            </span>
          </Link>
        ) : null}

        <section>
          <h2 className="mb-3 text-lg font-bold">Atividade dos seus grupos</h2>
          <EmptyState icon={<Users />} title={groupsCount ? "Nada por aqui ainda" : "Você ainda não está em um grupo"}>
            {groupsCount
              ? "Quando alguém começar uma farra, postar fotos ou subir no ranking, aparece aqui."
              : "Crie um grupo ou entre com o convite de um amigo para ver o que a galera está aprontando."}
          </EmptyState>
        </section>
      </main>
    </>
  );
}

function Stat({ label, value, icon }: { label: string; value: string; icon?: React.ReactNode }) {
  return (
    <div className="rounded-2xl bg-bg-2/70 px-1 py-2.5">
      <dd className="flex items-center justify-center gap-1 text-lg font-bold tabular-nums">
        {icon}
        {value}
      </dd>
      <dt className="text-[11px] text-muted">{label}</dt>
    </div>
  );
}
