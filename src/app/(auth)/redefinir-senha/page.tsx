"use client";

import { PasswordToggle } from "@/components/auth/PasswordToggle";
import { Button } from "@/components/ui/Button";
import { Field, FormMessage } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import { fieldErrors, newPasswordSchema } from "@/lib/validation";
import { useRouter } from "next/navigation";
import { useState } from "react";

export default function ResetPassword() {
  const router = useRouter();
  const [form, setForm] = useState({ password: "", confirmPassword: "" });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);
  const [show, setShow] = useState(false);

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    const parsed = newPasswordSchema.safeParse(form);
    if (!parsed.success) return setErrors(fieldErrors(parsed.error));
    setLoading(true);
    const { error } = await createClient().auth.updateUser({ password: parsed.data.password });
    setLoading(false);
    if (error) {
      setError(
        error.message.toLowerCase().includes("session") ? "O link expirou. Peça um novo em “Esqueci minha senha”." : friendlyError(error),
      );
      return;
    }
    router.replace("/inicio");
    router.refresh();
  }

  return (
    <>
      <h1 className="mt-6 text-3xl font-bold">Nova senha</h1>
      <p className="mt-2 text-muted">Escolha uma senha nova para sua conta.</p>
      <form onSubmit={onSubmit} className="mt-8 flex flex-col gap-4" noValidate>
        {error ? <FormMessage>{error}</FormMessage> : null}
        <Field
          label="Nova senha"
          name="password"
          type={show ? "text" : "password"}
          autoComplete="new-password"
          value={form.password}
          onChange={(e) => setForm({ ...form, password: e.target.value })}
          error={errors.password}
          right={<PasswordToggle shown={show} onToggle={() => setShow(!show)} />}
        />
        <Field
          label="Confirmar nova senha"
          name="confirmPassword"
          type={show ? "text" : "password"}
          autoComplete="new-password"
          value={form.confirmPassword}
          onChange={(e) => setForm({ ...form, confirmPassword: e.target.value })}
          error={errors.confirmPassword}
        />
        <Button type="submit" loading={loading}>
          Salvar senha
        </Button>
      </form>
    </>
  );
}
