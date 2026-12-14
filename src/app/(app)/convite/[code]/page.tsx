import { GroupAvatar } from "@/components/groups/GroupAvatar";
import { ButtonLink } from "@/components/ui/Button";
import { getMe } from "@/lib/data";
import { parseInviteCode } from "@/lib/groups";
import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { JoinButton } from "./JoinButton";

export const metadata: Metadata = { title: "Convite" };

type Preview = { group_id: string; name: string; avatar_path: string | null; member_count: number; valid: boolean };

export default async function InvitePage({ params }: { params: Promise<{ code: string }> }) {
  const code = parseInviteCode((await params).code);
  const { supabase, userId } = await getMe();
  const { data } = await supabase.rpc("invite_preview", { p_code: code });
  const preview = ((data ?? []) as Preview[])[0];

  if (preview) {
    const { data: member } = await supabase.from("group_members").select("group_id").eq("group_id", preview.group_id).eq("user_id", userId).maybeSingle();
    if (member) redirect(`/grupos/${preview.group_id}`);
  }

  return (
    <main className="flex min-h-[70dvh] flex-col items-center justify-center px-6 text-center animate-rise">
      {preview?.valid ? (
        <>
          <GroupAvatar path={preview.avatar_path} name={preview.name} size={96} />
          <p className="mt-6 text-muted">Você foi convidado para</p>
          <h1 className="mt-1 text-3xl font-bold">{preview.name}</h1>
          <p className="mt-2 text-sm text-muted">
            {preview.member_count} {Number(preview.member_count) === 1 ? "membro" : "membros"} · grupo privado
          </p>
          <JoinButton code={code} />
        </>
      ) : (
        <>
          <h1 className="text-2xl font-bold">Convite inválido</h1>
          <p className="mt-2 text-muted">Esse convite expirou, foi revogado ou o código está errado. Peça um novo para quem te convidou.</p>
          <ButtonLink href="/grupos" variant="secondary" className="mt-8">
            Ver meus grupos
          </ButtonLink>
        </>
      )}
    </main>
  );
}
