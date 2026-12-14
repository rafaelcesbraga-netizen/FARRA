"use client";

import { Button } from "@/components/ui/Button";
import { Field, FormMessage } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import { useState } from "react";

export default function ForgotPassword() {
  const [email, setEmail] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [sent, setSent] = useState(false);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    if (!/^\S+@\S+\.\S+$/.test(email.trim())) {
      setError("Informe um e-mail válido.");
      return;
    }
    setLoading(true);
    setError("");
    const { error } = await createClient().auth.resetPasswordForEmail(email.trim().toLowerCase(), {
      redirectTo: `${window.location.origin}/auth/confirm?next=/redefinir-senha`,
    });
    setLoading(false);
    if (error) setError(friendlyError(error));
    else setSent(true);
  }

  return (
    <>
      <h1 className="mt-6 text-3xl font-bold">Esqueci minha senha</h1>
      <p className="mt-2 text-muted">Mandamos um link para você criar uma senha nova.</p>
      <form onSubmit={onSubmit} className="mt-8 flex flex-col gap-4" noValidate>
        {error ? <FormMessage>{error}</FormMessage> : null}
        {sent ? (
          <FormMessage kind="success">Se existir uma conta com esse e-mail, o link chega em instantes. Olhe também o spam.</FormMessage>
        ) : null}
        <Field label="E-mail" name="email" type="email" autoComplete="email" inputMode="email" value={email} onChange={(e) => setEmail(e.target.value)} />
        <Button type="submit" loading={loading}>
          Enviar link
        </Button>
      </form>
    </>
  );
}
