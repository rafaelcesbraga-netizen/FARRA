import { ButtonLink } from "@/components/ui/Button";
import { Logo } from "@/components/ui/Logo";

export default function NotFound() {
  return (
    <main className="mx-auto flex min-h-dvh max-w-md flex-col items-center justify-center gap-4 px-6 text-center">
      <Logo />
      <h1 className="text-2xl font-bold">Essa página sumiu na noite</h1>
      <p className="text-muted">O link pode estar errado ou a página foi removida.</p>
      <ButtonLink href="/inicio" className="mt-4">
        Voltar para o início
      </ButtonLink>
    </main>
  );
}
