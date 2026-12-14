import { PageHeader } from "@/components/app/PageHeader";
import { getMe } from "@/lib/data";
import type { Metadata } from "next";
import { Settings } from "./Settings";

export const metadata: Metadata = { title: "Configurações" };

export default async function Page() {
  const { supabase, userId, email, profile } = await getMe();
  const [{ data: prefs }, { data: privacy }] = await Promise.all([
    supabase.from("user_preferences").select("*").eq("user_id", userId).single(),
    supabase.from("privacy_settings").select("*").eq("user_id", userId).single(),
  ]);
  return (
    <>
      <PageHeader title="Configurações" back="/perfil" />
      <Settings userId={userId} email={email} username={profile.username} prefs={prefs} privacy={privacy} />
    </>
  );
}
