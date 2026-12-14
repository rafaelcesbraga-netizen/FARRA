import { Avatar } from "@/components/ui/Avatar";
import { ButtonLink } from "@/components/ui/Button";
import { EmptyState } from "@/components/ui/EmptyState";
import { displayName, getHomeStats, getMe, getMyGroupsCount } from "@/lib/data";
import { publicImageUrl } from "@/lib/images";
import { Award, History, Pencil, Settings } from "lucide-react";
import type { Metadata } from "next";
import Link from "next/link";

export const metadata: Metadata = { title: "Perfil" };

export default async function ProfilePage() {
  const [{ profile }, stats, groups] = await Promise.all([getMe(), getHomeStats(), getMyGroupsCount()]);
  const name = displayName(profile);
  const cover = publicImageUrl("avatars", profile.cover_path);
  const fmt = (n: number) => new Intl.NumberFormat("pt-BR", { maximumFractionDigits: 1 }).format(n);

  return (
    <main className="animate-rise">
      <div className="relative h-44 w-full overflow-hidden bg-card">
        {cover ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={cover} alt="" className="size-full object-cover" />
        ) : (
          <div className="size-full" style={{ background: `linear-gradient(135deg, ${profile.accent_color}55, #121212 70%)` }} />
        )}
        <div className="absolute inset-x-0 bottom-0 h-20 bg-gradient-to-t from-bg to-transparent" />
        <Link href="/configuracoes" aria-label="Configurações" className="glass absolute right-3 top-3 flex size-10 items-center justify-center rounded-full">
          <Settings className="size-5" />
        </Link>
      </div>

      <section className="-mt-14 px-4">
        <Avatar path={profile.avatar_path} name={name} size={104} ring={profile.accent_color} />
        <div className="mt-3 flex items-start justify-between gap-3">
          <div className="min-w-0">
            <h1 className="truncate text-2xl font-bold">{name}</h1>
            <p className="text-muted">@{profile.username}</p>
          </div>
          <ButtonLink href="/perfil/editar" variant="secondary" className="!h-10 !min-h-10 shrink-0 !px-4 text-sm">
            <Pencil className="size-4" /> Editar
          </ButtonLink>
        </div>
        {profile.bio ? <p className="mt-3 whitespace-pre-line text-[15px] leading-relaxed">{profile.bio}</p> : null}

        <dl className="mt-6 grid grid-cols-3 gap-2 text-center">
          <Big label="Pontos" value={stats ? fmt(Number(stats.total_points)) : "—"} accent={profile.accent_color} />
          <Big label="Geral" value={stats?.position_all ? `${stats.position_all}º` : "—"} />
          <Big label="No mês" value={stats?.position_month ? `${stats.position_month}º` : "—"} />
          <Big label="Farras" value={String(stats?.events_count ?? 0)} />
          <Big label="Grupos" value={String(groups)} />
          <Big label="Sequência" value={String(stats?.weekend_streak ?? 0)} />
        </dl>
      </section>

      <section className="mt-8 px-4">
        <h2 className="mb-3 text-lg font-bold">Conquistas</h2>
        <EmptyState icon={<Award />} title="Nenhuma medalha ainda">
          Participe da sua primeira farra para desbloquear a medalha Estreante.
        </EmptyState>
      </section>

      <section className="mt-8 px-4">
        <h2 className="mb-3 text-lg font-bold">Histórico</h2>
        <EmptyState icon={<History />} title="Sua história começa na primeira noite" />
      </section>
    </main>
  );
}

function Big({ label, value, accent }: { label: string; value: string; accent?: string }) {
  return (
    <div className="rounded-2xl bg-card py-3">
      <dd className="text-xl font-bold tabular-nums" style={accent ? { color: accent } : undefined}>
        {value}
      </dd>
      <dt className="text-xs text-muted">{label}</dt>
    </div>
  );
}
