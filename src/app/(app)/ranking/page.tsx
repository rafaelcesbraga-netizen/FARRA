import { PageHeader } from "@/components/app/PageHeader";
import { Avatar } from "@/components/ui/Avatar";
import { EmptyState } from "@/components/ui/EmptyState";
import { displayName, getMe } from "@/lib/data";
import { fmtPoints, PERIODS, periodStart } from "@/lib/events";
import type { RankingRow } from "@/lib/types";
import { Crown, Trophy } from "lucide-react";
import type { Metadata } from "next";
import Link from "next/link";

export const metadata: Metadata = { title: "Ranking" };

const PODIUM = ["#FFD700", "#C0C0C0", "#CD7F32"];

export default async function RankingPage({ searchParams }: { searchParams: Promise<{ periodo?: string; grupo?: string }> }) {
  const sp = await searchParams;
  const period = PERIODS.some((p) => p.value === sp.periodo) ? sp.periodo! : "geral";
  const { supabase, userId } = await getMe();

  const { data: groupsData } = await supabase.from("group_members").select("group:groups(id, name)").eq("user_id", userId);
  const groups = ((groupsData ?? []) as unknown as { group: { id: string; name: string } | null }[]).map((g) => g.group).filter(Boolean) as { id: string; name: string }[];
  const groupId = groups.some((g) => g.id === sp.grupo) ? sp.grupo! : null;
  const from = periodStart(period);

  const { data } = groupId
    ? await supabase.rpc("group_ranking", { p_group_id: groupId, p_from: from })
    : await supabase.rpc("circle_ranking", { p_from: from });
  const rows = (data ?? []) as RankingRow[];
  const hasPoints = rows.some((r) => Number(r.points) !== 0);
  const top = rows.slice(0, 3);
  const podium = [top[1], top[0], top[2]].filter(Boolean);
  const mine = rows.find((r) => r.user_id === userId);

  const href = (p: string, g: string | null) => `/ranking?periodo=${p}${g ? `&grupo=${g}` : ""}`;

  return (
    <>
      <PageHeader title="Ranking" />
      <main className="flex flex-col gap-5 px-4 animate-rise">
        <nav className="flex gap-2 overflow-x-auto pb-1" aria-label="Grupo">
          <Chip href={href(period, null)} on={!groupId}>
            Todos os grupos
          </Chip>
          {groups.map((g) => (
            <Chip key={g.id} href={href(period, g.id)} on={groupId === g.id}>
              {g.name}
            </Chip>
          ))}
        </nav>
        <nav className="grid grid-cols-4 gap-1 rounded-full bg-card p-1" aria-label="Período">
          {PERIODS.map((p) => (
            <Link
              key={p.value}
              href={href(p.value, groupId)}
              className={`rounded-full py-2 text-center text-sm font-medium transition ${period === p.value ? "bg-pink text-bg" : "text-muted"}`}
            >
              {p.label}
            </Link>
          ))}
        </nav>

        {!groups.length ? (
          <EmptyState icon={<Trophy />} title="Sem ranking ainda">
            Entre em um grupo e registre a primeira farra para aparecer aqui.
          </EmptyState>
        ) : !hasPoints ? (
          <EmptyState icon={<Trophy />} title="Ninguém pontuou nesse período">
            Os pontos aparecem assim que alguém registrar algo numa farra.
          </EmptyState>
        ) : (
          <>
            <section className="flex items-end justify-center gap-3 pt-6">
              {podium.map((r) => {
                const pos = Number(r.rank_position);
                const n = displayName(r);
                return (
                  <div key={r.user_id} className="flex w-[30%] flex-col items-center">
                    {pos === 1 ? <Crown className="mb-1 size-7 text-gold" fill="#FFD700" /> : null}
                    <Avatar path={r.avatar_path} name={n} size={pos === 1 ? 88 : 64} ring={PODIUM[pos - 1]} />
                    <p className="mt-2 w-full truncate text-center text-sm font-semibold">{r.first_name || r.username}</p>
                    <p className="text-sm font-bold tabular-nums" style={{ color: PODIUM[pos - 1] }}>
                      {fmtPoints(Number(r.points))}
                    </p>
                    <div
                      className="mt-2 flex w-full items-start justify-center rounded-t-2xl pt-2 text-lg font-extrabold"
                      style={{ height: pos === 1 ? 72 : pos === 2 ? 52 : 36, background: `${PODIUM[pos - 1]}22`, color: PODIUM[pos - 1] }}
                    >
                      {pos}
                    </div>
                  </div>
                );
              })}
            </section>
            <ol className="flex flex-col gap-1.5">
              {rows.slice(3).map((r) => {
                const n = displayName(r);
                return (
                  <li key={r.user_id} className={`flex items-center gap-3 rounded-2xl px-3 py-2.5 ${r.user_id === userId ? "bg-pink/10 ring-1 ring-pink/30" : "bg-card"}`}>
                    <span className="w-6 text-center font-bold tabular-nums text-muted">{r.rank_position}</span>
                    <Avatar path={r.avatar_path} name={n} size={36} />
                    <span className="min-w-0 flex-1 truncate font-medium">{n}</span>
                    <span className="font-bold tabular-nums">{fmtPoints(Number(r.points))}</span>
                  </li>
                );
              })}
            </ol>
            {mine && Number(mine.rank_position) > 3 ? (
              <p className="text-center text-sm text-muted">
                Você está em <span className="font-semibold text-pink">{mine.rank_position}º</span> com {fmtPoints(Number(mine.points))} pontos.
              </p>
            ) : null}
          </>
        )}
      </main>
    </>
  );
}

function Chip({ href, on, children }: { href: string; on: boolean; children: React.ReactNode }) {
  return (
    <Link href={href} className={`shrink-0 rounded-full border px-4 py-2 text-sm transition ${on ? "border-pink bg-pink/10 text-pink" : "border-line text-muted"}`}>
      {children}
    </Link>
  );
}
