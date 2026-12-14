import { PageHeader } from "@/components/app/PageHeader";
import { ButtonLink } from "@/components/ui/Button";
import { EmptyState } from "@/components/ui/EmptyState";
import { getHomeStats, getMe } from "@/lib/data";
import type { MiniProfile } from "@/lib/types";
import { Users } from "lucide-react";
import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { NewEventForm, type GroupOption } from "./NewEventForm";

export const metadata: Metadata = { title: "Começar a noite" };

type Row = { group: { id: string; name: string; archived_at: string | null; group_members: { user_id: string; profile: MiniProfile | null }[] } | null };

export default async function Page({ searchParams }: { searchParams: Promise<{ grupo?: string; nova?: string }> }) {
  const { grupo, nova } = await searchParams;
  const [{ supabase, userId }, stats] = await Promise.all([getMe(), getHomeStats()]);
  if (stats?.active_event_id && !nova) redirect(`/farra/${stats.active_event_id}`);

  const { data } = await supabase
    .from("group_members")
    .select("group:groups(id, name, archived_at, group_members(user_id, profile:profiles(id, username, first_name, last_name, avatar_path)))")
    .eq("user_id", userId);
  const groups: GroupOption[] = ((data ?? []) as unknown as Row[])
    .map((r) => r.group)
    .filter((g): g is NonNullable<Row["group"]> => Boolean(g && !g.archived_at))
    .map((g) => ({
      id: g.id,
      name: g.name,
      members: g.group_members.map((m) => m.profile).filter((p): p is MiniProfile => Boolean(p)),
    }));

  return (
    <>
      <PageHeader title="Começar a noite" />
      {groups.length ? (
        <NewEventForm groups={groups} me={userId} initialGroup={groups.some((g) => g.id === grupo) ? grupo! : groups[0].id} />
      ) : (
        <div className="px-4 pt-2">
          <EmptyState icon={<Users />} title="Primeiro, um grupo" action={<ButtonLink href="/grupos/novo">Criar grupo</ButtonLink>}>
            Toda farra acontece dentro de um grupo. Crie o seu ou entre com o convite de um amigo.
          </EmptyState>
        </div>
      )}
    </>
  );
}
