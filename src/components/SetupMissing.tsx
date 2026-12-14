import { Logo } from "@/components/ui/Logo";

/** Mostrado quando o .env.local ainda não foi preenchido. Nada aqui é simulado. */
export function SetupMissing() {
  return (
    <main className="mx-auto flex min-h-dvh max-w-md flex-col justify-center gap-6 px-6">
      <Logo size="md" />
      <h1 className="text-2xl font-bold">Falta conectar o banco de dados</h1>
      <p className="text-muted">
        O FARRA precisa de um projeto Supabase para funcionar. Crie o arquivo <code className="text-pink">.env.local</code> na
        pasta do projeto (copie o <code className="text-pink">.env.example</code>) e preencha a URL e a chave pública.
      </p>
      <p className="text-muted">
        O passo a passo completo está no arquivo <code className="text-pink">LEIAME.md</code>. Depois de salvar, reinicie com{" "}
        <code className="text-pink">npm run dev</code>.
      </p>
    </main>
  );
}
