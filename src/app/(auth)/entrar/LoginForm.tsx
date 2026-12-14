"use client";

import { GoogleButton } from "@/components/auth/GoogleButton";
import { PasswordToggle } from "@/components/auth/PasswordToggle";
import { Button } from "@/components/ui/Button";
import { Field, FormMessage } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import { useState } from "react";

function safeNext(v: string | null) {
  return v && v.startsWith("/") && !v.startsWith("//") ? v : "/inicio";
}

const ERROS: Record<string, string> = {
  link: "Esse link abriu num navegador diferente do cadastro. Se era a confirmação do e-mail, ela normalmente já foi feita: entre abaixo com seu e-mail e senha.",
  perfil: "Seu login funcionou, mas o seu perfil não foi encontrado no banco do FARRA. Rode o arquivo supabase/corrigir_perfis.sql no Supabase e entre de novo.",
  acesso: "Seu login funcionou, mas o banco do FARRA ainda não liberou o acesso às tabelas. Rode o arquivo supabase/liberar_acesso.sql no Supabase e entre de novo.",
};

export function LoginForm() {
  const router = useRouter();
  const params = useSearchParams();
  const next = safeNext(params.get("next"));
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [show, setShow] = useState(false);
  const [error, setError] = useState(ERROS[params.get("erro") ?? ""] ?? "");
  const [loading, setLoading] = useState(false);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (!email.includes("@") || email.trim().startsWith("@")) {
      setError("Use o e-mail do cadastro (ex.: nome@gmail.com), não o seu @ do FARRA.");
      return;
    }
    setLoading(true);
    setError("");
    const { error } = await createClient().auth.signInWithPassword({ email: email.trim(), password });
    if (error) {
      setError(friendlyError(error));
      setLoading(false);
      return;
    }
    router.replace(next);
    router.refresh();
  }

  return (
    <form onSubmit={onSubmit} className="mt-8 flex flex-col gap-4" noValidate>
      {params.get("confirmado") ? <FormMessage kind="success">E-mail confirmado! Agora é só entrar.</FormMessage> : null}
      {error ? <FormMessage>{error}</FormMessage> : null}
      <Field label="E-mail do cadastro" name="email" type="email" placeholder="nome@gmail.com" autoComplete="email" inputMode="email" required value={email} onChange={(e) => setEmail(e.target.value)} />
      <Field
        label="Senha"
        name="password"
        type={show ? "text" : "password"}
        autoComplete="current-password"
        required
        value={password}
        onChange={(e) => setPassword(e.target.value)}
        right={<PasswordToggle shown={show} onToggle={() => setShow(!show)} />}
      />
      <Link href="/esqueci-senha" className="-mt-1 self-end text-sm text-muted hover:text-pink">
        Esqueci minha senha
      </Link>
      <Button type="submit" loading={loading} className="mt-2">
        Entrar
      </Button>
      <div className="my-2 flex items-center gap-3 text-xs text-muted">
        <span className="h-px flex-1 bg-line" /> ou <span className="h-px flex-1 bg-line" />
      </div>
      <GoogleButton next={next} />
      <p className="mt-4 text-center text-sm text-muted">
        Ainda não tem conta?{" "}
        <Link href="/criar-conta" className="font-semibold text-pink">
          Criar conta
        </Link>
      </p>
    </form>
  );
}
