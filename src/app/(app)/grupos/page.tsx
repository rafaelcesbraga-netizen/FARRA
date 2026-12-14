import { PageHeader } from "@/components/app/PageHeader";
import { GroupAvatar } from "@/components/groups/GroupAvatar";
import { ButtonLink } from "@/components/ui/Button";
import { EmptyState } from "@/components/ui/EmptyState";
import { getMe } from "@/lib/data";
import { ROLE_LABEL } from "@/lib/groups";
import type { Group, MemberRole } from "@/lib/types";
import { ChevronRight, Plus, Users } from "lucide-react";
import type { Metadata } from "next";
import Link from "next/link";
import { JoinByCode } from "./JoinByCode";

export const metadata: Metadata = { title: "Grupos" };

type Row = { role: MemberRole; group: (Group & { group_members: { count: number }[] }) | null };

export default async function GroupsPage() {
  const { supabase, userId } = await getMe();
  const { data, error } = await supabase
    .from("group_members")
    .select("role, group:groups(*, group_members(count))")
    .eq("user_id", userId)
    .order("joined_at", { ascending: false });
  const rows = ((data ?? []) as unknown as Row[]).filter((r) => r.group);
  const active = rows.filter((r) => !r.group!.archived_at);
  const archived = rows.filter((r) => r.group!.archived_at);

  return (
    <>
      <PageHeader
        title="Grupos"
        right={
          <Link href="/grupos/novo" aria-label="Criar grupo" className="flex size-10 items-center justify-center rounded-full bg-card text-pink">
            <Plus />
          </Link>
        }
      />
      <main className="flex flex-col gap-6 px-4 animate-rise">
        {error ? <p className="text-sm text-minus">Não foi possível carregar seus grupos.</p> : null}
        {active.length ? (
          <ul className="flex flex-col gap-2">
            {active.map(({ role, group }) => (
              <GroupRow key={group!.id} group={group!} role={role} />
            ))}
          </ul>
        ) : (
          <EmptyState icon={<Users />} title="Nenhum grupo ainda" action={<ButtonLink href="/grupos/novo">Criar grupo</ButtonLink>}>
            Crie o grupo da sua galera ou entre com o código que um amigo te mandou.
          </EmptyState>
        )}

        <JoinByCode />

        {archived.length ? (
          <section>
            <h2 className="mb-2 text-sm font-semibold uppercase tracking-wider text-muted">Arquivados</h2>
            <ul className="flex flex-col gap-2 opacity-60">
              {archived.map(({ role, group }) => (
                <GroupRow key={group!.id} group={group!} role={role} />
              ))}
            </ul>
          </section>
        ) : null}
      </main>
    </>
  );
}

function GroupRow({ group, role }: { group: Group & { group_members: { count: number }[] }; role: MemberRole }) {
  const count = group.group_members?.[0]?.count ?? 0;
  return (
    <li>
      <Link href={`/grupos/${group.id}`} className="flex items-center gap-4 rounded-[var(--radius-card)] bg-card p-3 transition active:scale-[0.99]">
        <GroupAvatar path={group.avatar_path} name={group.name} />
        <span className="min-w-0 flex-1">
          <span className="block truncate font-semibold">{group.name}</span>
          <span className="block text-sm text-muted">
            {count} {count === 1 ? "membro" : "membros"}
            {role !== "member" ? ` · ${ROLE_LABEL[role]}` : ""}
          </span>
        </span>
        <ChevronRight className="size-5 text-muted" />
      </Link>
    </li>
  );
}
