import { PageHeader } from "@/components/app/PageHeader";
import { getMe } from "@/lib/data";
import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { LiveMap, type Share } from "./LiveMap";

export const metadata: Metadata = { title: "Localização" };

export default async function LocationPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, userId } = await getMe();
  // RLS: só quem compartilha e o amigo escolhido conseguem ler
  const { data } = await supabase
    .from("location_shares")
    .select("id, event_id, sharer_id, viewer_id, lat, lng, accuracy_m, located_at, expires_at, stopped_at, sharer:profiles!location_shares_sharer_id_fkey(first_name, username)")
    .eq("id", id)
    .maybeSingle();
  if (!data) notFound();
  const share = data as unknown as Share & { sharer: { first_name: string | null; username: string } | null };
  const name = share.sharer?.first_name || share.sharer?.username || "Seu amigo";

  return (
    <main className="pb-10">
      <PageHeader title={share.sharer_id === userId ? "Sua localização" : `Onde está ${name}`} back={`/farra/${share.event_id}`} />
      <LiveMap initial={share} name={name} isSharer={share.sharer_id === userId} />
    </main>
  );
}
