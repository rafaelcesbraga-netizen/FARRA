import { BottomNav } from "@/components/app/BottomNav";
import { ReduceMotion } from "@/components/app/ReduceMotion";
import { LocationSharer } from "@/components/app/LocationSharer";
import { SetupMissing } from "@/components/SetupMissing";
import { getMe, getPrefs } from "@/lib/data";
import { isSupabaseConfigured } from "@/lib/env";
import { APP_BACKGROUNDS } from "@/lib/images";
import { redirect } from "next/navigation";

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  if (!isSupabaseConfigured) return <SetupMissing />;
  const [{ profile }, prefs] = await Promise.all([getMe(), getPrefs()]);
  if (!profile.onboarded) redirect("/completar-perfil");
  const bg = APP_BACKGROUNDS[profile.app_background] ?? APP_BACKGROUNDS.default;
  return (
    <div
      className="min-h-dvh"
      style={{ background: bg.css, backgroundAttachment: "fixed", ["--accent" as string]: profile.accent_color }}
    >
      <div className="mx-auto min-h-dvh max-w-md pb-28 safe-top">{children}</div>
      <BottomNav />
      <ReduceMotion on={prefs.reduceMotion} />
      <LocationSharer userId={profile.id} />
    </div>
  );
}
