import { SetupMissing } from "@/components/SetupMissing";
import { ButtonLink } from "@/components/ui/Button";
import { Logo } from "@/components/ui/Logo";
import { isSupabaseConfigured } from "@/lib/env";
import Link from "next/link";

export default function Welcome() {
  if (!isSupabaseConfigured) return <SetupMissing />;
  return (
    <main
      className="relative mx-auto flex min-h-dvh max-w-md flex-col px-6 safe-top"
      style={{ background: "radial-gradient(100% 55% at 50% 0%, rgba(255,126,182,0.16), transparent 70%)" }}
    >
      <section className="flex flex-1 flex-col items-center justify-center text-center">
        <div className="animate-rise">
          <Logo size="xl" className="animate-glow" />
        </div>
        <p className="mt-4 text-lg text-muted animate-rise" style={{ animationDelay: "0.35s" }}>
          Toda noite tem uma história.
        </p>
      </section>
      <section className="flex flex-col gap-3 pb-10 safe-bottom animate-rise" style={{ animationDelay: "0.7s" }}>
        <ButtonLink href="/entrar">Entrar</ButtonLink>
        <ButtonLink href="/criar-conta" variant="secondary">
          Criar conta
        </ButtonLink>
        <Link href="/esqueci-senha" className="mt-2 text-center text-sm text-muted hover:text-text">
          Esqueci minha senha
        </Link>
      </section>
    </main>
  );
}
