import { SetupMissing } from "@/components/SetupMissing";
import { Logo } from "@/components/ui/Logo";
import { isSupabaseConfigured } from "@/lib/env";
import { ChevronLeft } from "lucide-react";
import Link from "next/link";

export default function AuthLayout({ children }: { children: React.ReactNode }) {
  if (!isSupabaseConfigured) return <SetupMissing />;
  return (
    <main className="mx-auto min-h-dvh max-w-md px-6 pb-12 safe-top">
      <header className="flex h-16 items-center justify-between">
        <Link href="/" aria-label="Voltar" className="-ml-2 flex size-10 items-center justify-center rounded-full text-muted hover:text-text">
          <ChevronLeft />
        </Link>
        <Logo size="sm" />
        <span className="size-10" />
      </header>
      <div className="animate-rise">{children}</div>
    </main>
  );
}
