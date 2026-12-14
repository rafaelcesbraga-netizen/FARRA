import { SetupMissing } from "@/components/SetupMissing";
import { Logo } from "@/components/ui/Logo";
import { getMe } from "@/lib/data";
import { isSupabaseConfigured } from "@/lib/env";
import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { CompleteProfileForm } from "./CompleteProfileForm";

export const metadata: Metadata = { title: "Complete seu perfil" };

export default async function Page() {
  if (!isSupabaseConfigured) return <SetupMissing />;
  const { profile } = await getMe();
  if (profile.onboarded) redirect("/inicio");
  return (
    <main className="mx-auto min-h-dvh max-w-md px-6 pb-12 safe-top">
      <header className="flex h-16 items-center justify-center">
        <Logo size="sm" />
      </header>
      <h1 className="mt-6 text-3xl font-bold">Quase lá</h1>
      <p className="mt-2 text-muted">Só faltam alguns dados para entrar na farra.</p>
      <CompleteProfileForm profile={profile} />
    </main>
  );
}
