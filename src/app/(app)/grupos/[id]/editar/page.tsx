import { PageHeader } from "@/components/app/PageHeader";
import { getMe } from "@/lib/data";
import { isAdminRole } from "@/lib/groups";
import type { Group, MemberRole } from "@/lib/types";
import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { EditGroupForm } from "./EditGroupForm";

export const metadata: Metadata = { title: "Editar grupo" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, userId } = await getMe();
  const [{ data: group }, { data: me }] = await Promise.all([
    supabase.from("groups").select("*").eq("id", id).maybeSingle<Group>(),
    supabase.from("group_members").select("role").eq("group_id", id).eq("user_id", userId).maybeSingle<{ role: MemberRole }>(),
  ]);
  if (!group) notFound();
  if (!isAdminRole(me?.role)) redirect(`/grupos/${id}`);
  return (
    <>
      <PageHeader title="Editar grupo" back={`/grupos/${id}`} />
      <EditGroupForm group={group} />
    </>
  );
}
