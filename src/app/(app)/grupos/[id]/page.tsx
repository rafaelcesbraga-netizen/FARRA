import { FixedConfirmationRule } from "@/components/app/FixedConfirmationRule";
import { GroupAvatar } from "@/components/groups/GroupAvatar";
import { Avatar } from "@/components/ui/Avatar";
import { EmptyState } from "@/components/ui/EmptyState";
import { ButtonLink } from "@/components/ui/Button";
import { eventTypeLabel } from "@/lib/events";
import { displayName, getMe, getOrigin } from "@/lib/data";
import { isAdminRole, ROLE_LABEL } from "@/lib/groups";
import { publicImageUrl } from "@/lib/images";
import type { Group, GroupInvite, GroupMember, MemberRole, RankingRow } from "@/lib/types";
import { Archive, ChevronLeft, PartyPopper, Pencil } from "lucide-react";
import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { InvitePanel } from "./InvitePanel";
import { LeaveGroup, MemberMenu } from "./MemberActions";

export const metadata: Metadata = { title: "Grupo" };

type ScoreRule = { activity_key: string; label: string; base_points: number; requires_confirmation?: boolean; is_private?: boolean; sort_order?: number };

const fmt = (n: number) => new Intl.NumberFormat("pt-BR", { maximumFractionDigits: 1 }).format(n);
const PODIUM = ["#FFD700", "#C0C0C0", "#CD7F32"];

export default async function GroupPage({ params, searchParams }: { params: Promise<{ id: string }>; searchParams: Promise<{ novo?: string }> }) {
  const [{ id }, { novo }] = await Promise.all([params, searchParams]);
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, userId } = await getMe();

  const { data: group } = await supabase.from("groups").select("*").eq("id", id).maybeSingle<Group>();
  if (!group) notFound();
  const scoreRules = ((group as unknown as { scoring_rules?: ScoreRule[] }).scoring_rules ?? [])
    .slice()
    .sort((a, b) => (a.sort_order ?? 0) - (b.sort_order ?? 0));

  const [{ data: membersData }, { data: rankingData }, { data: eventsData }] = await Promise.all([
    supabase
      .from("group_members")
      .select("user_id, role, joined_at, profile:profiles(id, username, first_name, last_name, avatar_path)")
      .eq("group_id", id)
      .order("joined_at"),
    supabase.rpc("group_ranking", { p_group_id: id }),
    supabase
      .from("events")
      .select("id, name, event_type, starts_at, status, event_participants(count)")
      .eq("group_id", id)
      .order("starts_at", { ascending: false })
      .limit(30),
  ]);
  const events = (eventsData ?? []) as unknown as { id: string; name: string; event_type: string; starts_at: string; status: string; event_participants: { count: number }[] }[];
  const members = (membersData ?? []) as unknown as GroupMember[];
  const ranking = (rankingData ?? []) as RankingRow[];
  const myRole: MemberRole | undefined = members.find((m) => m.user_id === userId)?.role;
  const admin = isAdminRole(myRole);

  let invites: GroupInvite[] = [];
  if (admin) {
    const { data } = await supabase
      .from("group_invites")
      .select("id, code, invited_user_id, expires_at, max_uses, uses, revoked_at, created_at")
      .eq("group_id", id)
      .is("revoked_at", null)
      .gt("expires_at", new Date().toISOString())
      .order("created_at", { ascending: false });
    invites = (data ?? []) as GroupInvite[];
  }

  const cover = publicImageUrl("group-media", group.cover_path);
  const order: Record<MemberRole, number> = { owner: 0, admin: 1, member: 2 };
  const sortedMembers = [...members].sort((a, b) => order[a.role] - order[b.role]);

  return (
    <main className="animate-rise pb-6">
      <div className="relative h-40 w-full overflow-hidden bg-card">
        {cover ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={cover} alt="" className="size-full object-cover" />
        ) : (
          <div className="size-full bg-gradient-to-br from-pink/25 via-card to-bg" />
        )}
        <div className="absolute inset-x-0 bottom-0 h-16 bg-gradient-to-t from-bg to-transparent" />
        <Link href="/grupos" aria-label="Voltar" className="glass absolute left-3 top-3 flex size-10 items-center justify-center rounded-full">
          <ChevronLeft />
        </Link>
        {admin ? (
          <Link href={`/grupos/${id}/editar`} aria-label="Editar grupo" className="glass absolute right-3 top-3 flex size-10 items-center justify-center rounded-full">
            <Pencil className="size-5" />
          </Link>
        ) : null}
      </div>

      {/* relative z-10: a foto do grupo fica por cima da capa, inteira */}
      <section className="relative z-10 -mt-10 px-4">
        <GroupAvatar path={group.avatar_path} name={group.name} size={88} ring />
        <h1 className="mt-3 text-2xl font-bold">{group.name}</h1>
        <p className="text-sm text-muted">
          {members.length} {members.length === 1 ? "membro" : "membros"} · privado
          {group.archived_at ? " · arquivado" : ""}
        </p>
        {group.description ? <p className="mt-3 whitespace-pre-line">{group.description}</p> : null}
      </section>

      {novo && admin ? (
        <div className="mx-4 mt-5 rounded-[var(--radius-card)] border border-pink/30 bg-pink/5 p-4 text-sm">
          <strong className="text-pink">Grupo criado!</strong> Agora gere um convite aqui embaixo e mande para a galera.
        </div>
      ) : null}

      {group.archived_at ? (
        <div className="mx-4 mt-5 flex items-center gap-3 rounded-[var(--radius-card)] bg-card p-4 text-sm text-muted">
          <Archive className="size-5" /> Grupo arquivado: dá para ver o histórico, mas não criar farras nem convites.
        </div>
      ) : null}

      <Section title="Ranking geral">
        {ranking.length ? (
          <ol className="flex flex-col gap-1.5">
            {ranking.map((r) => {
              const name = displayName(r);
              const pos = Number(r.rank_position);
              const color = PODIUM[pos - 1];
              return (
                <li key={r.user_id} className={`flex items-center gap-3 rounded-2xl px-3 py-2.5 ${r.user_id === userId ? "bg-pink/10 ring-1 ring-pink/30" : "bg-card"}`}>
                  <span className="w-6 text-center font-bold tabular-nums" style={{ color: color ?? "#A3A3A3" }}>
                    {pos}
                  </span>
                  <Avatar path={r.avatar_path} name={name} size={36} ring={color} />
                  <span className="min-w-0 flex-1 truncate font-medium">{name}</span>
                  <span className="font-bold tabular-nums">{fmt(Number(r.points))}</span>
                </li>
              );
            })}
          </ol>
        ) : (
          <p className="text-sm text-muted">O ranking aparece quando o grupo tiver membros.</p>
        )}
      </Section>

      <Section title="Farras">
        {events.length ? (
          <ul className="flex flex-col gap-1.5">
            {events.map((e) => (
              <li key={e.id}>
                <Link href={`/farra/${e.id}`} className="flex items-center gap-3 rounded-2xl bg-card px-4 py-3">
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-medium">{e.name}</span>
                    <span className="block text-xs text-muted">
                      {eventTypeLabel(e.event_type)} · {new Date(e.starts_at).toLocaleDateString("pt-BR", { day: "2-digit", month: "short", year: "numeric", timeZone: "America/Sao_Paulo" })} ·{" "}
                      {e.event_participants?.[0]?.count ?? 0} pessoas
                    </span>
                  </span>
                  {e.status === "active" ? <span className="rounded-full bg-plus/10 px-2.5 py-1 text-[11px] font-semibold text-plus">AO VIVO</span> : null}
                </Link>
              </li>
            ))}
          </ul>
        ) : (
          <EmptyState
            icon={<PartyPopper />}
            title="Nenhuma farra registrada"
            action={!group.archived_at ? <ButtonLink href={`/nova-farra?grupo=${id}&nova=1`}>Começar farra</ButtonLink> : undefined}
          >
            A primeira história do grupo começa aqui.
          </EmptyState>
        )}
      </Section>

      {admin && !group.archived_at ? (
        <Section title="Convidar amigos">
          <InvitePanel groupId={id} groupName={group.name} origin={await getOrigin()} initial={invites} />
        </Section>
      ) : null}

      <Section title={`Membros (${members.length})`}>
        <ul className="flex flex-col gap-1.5">
          {sortedMembers.map((m) => {
            const p = m.profile;
            const name = p ? displayName(p) : "Usuário";
            return (
              <li key={m.user_id} className="flex items-center gap-3 rounded-2xl bg-card px-3 py-2.5">
                <Avatar path={p?.avatar_path} name={name} size={40} />
                <span className="min-w-0 flex-1">
                  <span className="block truncate font-medium">
                    {name}
                    {m.user_id === userId ? <span className="text-muted"> (você)</span> : null}
                  </span>
                  <span className="block text-xs text-muted">@{p?.username ?? "—"}</span>
                </span>
                {m.role !== "member" ? (
                  <span className={`rounded-full px-2.5 py-1 text-[11px] font-semibold ${m.role === "owner" ? "bg-gold/15 text-gold" : "bg-pink/15 text-pink"}`}>
                    {ROLE_LABEL[m.role]}
                  </span>
                ) : null}
                {admin && m.user_id !== userId && m.role !== "owner" ? <MemberMenu groupId={id} userId={m.user_id} role={m.role} name={name} iAmOwner={myRole === "owner"} /> : null}
              </li>
            );
          })}
        </ul>
      </Section>

      <Section title="Regras do grupo">
        <FixedConfirmationRule />
        {group.rules_text ? (
          <p className="mt-2 whitespace-pre-line rounded-[var(--radius-card)] bg-card p-4 text-[15px] leading-relaxed">{group.rules_text}</p>
        ) : admin && !group.archived_at ? (
          <p className="mt-2 text-sm text-muted">
            Quer combinar mais alguma regra?{" "}
            <Link href={`/grupos/${id}/editar`} className="font-semibold text-pink">
              Adicionar regras do grupo
            </Link>
          </p>
        ) : null}
      </Section>

      <Section title="Pontuação">
        <p className="text-sm text-muted">
          Multiplicador {fmt(Number(group.score_multiplier))}x. Pontos que cada coisa vale numa farra nova:
        </p>
        <ul className="mt-2 flex flex-col gap-1 text-sm">
          {scoreRules
            .filter((r) => !r.is_private && Number(r.base_points) !== 0)
            .map((r) => {
              const pts = Number(r.base_points) * Number(group.score_multiplier);
              return (
                <li key={r.activity_key} className="flex justify-between rounded-xl bg-card px-3 py-2">
                  <span>
                    {r.label}
                    {["beijo", "fora", "momento_especial"].includes(r.activity_key) ? <span className="text-muted"> · depois de Chegar em alguém (soma com os pontos da chegada)</span> : null}
                    {r.activity_key === "ficar_casal" ? <span className="text-muted"> · por denúncia de um amigo</span> : null}
                    {r.requires_confirmation && r.activity_key !== "ficar_casal" ? <span className="text-muted"> · precisa de um amigo confirmar</span> : null}
                  </span>
                  <span className={pts > 0 ? "font-semibold text-plus" : "font-semibold text-minus"}>
                    {pts > 0 ? "+" : "−"}
                    {fmt(Math.abs(pts))}
                  </span>
                </li>
              );
            })}
        </ul>
        <p className="mt-2 text-xs text-muted">Bebida e shot só aparecem para maiores de 18. &ldquo;Passar mal&rdquo; fica só pra você e não vale pontos.</p>
        <p className="mt-1 text-xs text-muted">
          Farras com mais de 1h30 ganham 2 desafios surpresa (20 min cada) e ponto em dobro (10 min) em momentos aleatórios.
        </p>
      </Section>

      {myRole ? (
        <div className="mt-8 px-4">
          <LeaveGroup groupId={id} userId={userId} isOwner={myRole === "owner"} />
        </div>
      ) : null}
    </main>
  );
}

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="mt-8 px-4">
      <h2 className="mb-3 text-lg font-bold">{title}</h2>
      {children}
    </section>
  );
}
