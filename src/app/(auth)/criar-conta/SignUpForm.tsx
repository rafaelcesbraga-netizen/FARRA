"use client";

import { GoogleButton } from "@/components/auth/GoogleButton";
import { PasswordToggle } from "@/components/auth/PasswordToggle";
import { usernameHint, useUsernameCheck } from "@/components/auth/useUsernameCheck";
import { Button } from "@/components/ui/Button";
import { Field, FormMessage, TextArea } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import { fieldErrors, signUpSchema } from "@/lib/validation";
import { MailCheck } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState } from "react";

const empty = { firstName: "", lastName: "", username: "", email: "", password: "", confirmPassword: "", birthDate: "", bio: "" };

export function SignUpForm() {
  const router = useRouter();
  const [form, setForm] = useState(empty);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [formError, setFormError] = useState("");
  const [loading, setLoading] = useState(false);
  const [show, setShow] = useState(false);
  const [sentTo, setSentTo] = useState("");
  const usernameState = useUsernameCheck(form.username);

  const set = (k: keyof typeof empty) => (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => {
    setForm((f) => ({ ...f, [k]: e.target.value }));
    setErrors((er) => ({ ...er, [k]: "" }));
  };

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setFormError("");
    const parsed = signUpSchema.safeParse(form);
    if (!parsed.success) {
      setErrors(fieldErrors(parsed.error));
      return;
    }
    if (usernameState === "taken") {
      setErrors({ username: "Este nome de usuário já está em uso" });
      return;
    }
    const d = parsed.data;
    setLoading(true);
    const supabase = createClient();
    const { data: free } = await supabase.rpc("username_available", { p_username: d.username });
    if (free === false) {
      setErrors({ username: "Este nome de usuário já está em uso" });
      setLoading(false);
      return;
    }
    const { data, error } = await supabase.auth.signUp({
      email: d.email,
      password: d.password,
      options: {
        emailRedirectTo: `${window.location.origin}/auth/confirm?next=/inicio`,
        data: { first_name: d.firstName, last_name: d.lastName, username: d.username, birth_date: d.birthDate, bio: d.bio },
      },
    });
    setLoading(false);
    if (error) {
      setFormError(friendlyError(error));
      return;
    }
    if (data.session) {
      router.replace("/inicio");
      router.refresh();
      return;
    }
    setSentTo(d.email);
  }

  if (sentTo) {
    return (
      <div className="mt-10 flex flex-col items-center text-center">
        <span className="flex size-16 items-center justify-center rounded-full bg-card text-pink">
          <MailCheck />
        </span>
        <h2 className="mt-5 text-2xl font-bold">Confira seu e-mail</h2>
        <p className="mt-2 text-muted">
          Mandamos um link de confirmação para <span className="text-text">{sentTo}</span>. Abra no celular em que você vai usar o
          FARRA. Não chegou? Olhe o spam.
        </p>
        <Link href="/entrar" className="mt-8 font-semibold text-pink">
          Já confirmei, quero entrar
        </Link>
      </div>
    );
  }

  return (
    <form onSubmit={onSubmit} className="mt-8 flex flex-col gap-4" noValidate>
      {formError ? <FormMessage>{formError}</FormMessage> : null}
      <div className="grid grid-cols-2 gap-3">
        <Field label="Nome" name="firstName" autoComplete="given-name" value={form.firstName} onChange={set("firstName")} error={errors.firstName} />
        <Field label="Sobrenome" name="lastName" autoComplete="family-name" value={form.lastName} onChange={set("lastName")} error={errors.lastName} />
      </div>
      <Field
        label="Nome de usuário"
        name="username"
        autoCapitalize="none"
        autoCorrect="off"
        spellCheck={false}
        placeholder="ex.: rafa.braga"
        value={form.username}
        onChange={set("username")}
        error={errors.username || (usernameState === "taken" ? "Já está em uso" : "")}
        hint={<span className={usernameState === "available" ? "text-plus" : ""}>{usernameHint(usernameState)}</span>}
      />
      <Field label="E-mail" name="email" type="email" autoComplete="email" inputMode="email" value={form.email} onChange={set("email")} error={errors.email} />
      <Field
        label="Data de nascimento"
        name="birthDate"
        type="date"
        value={form.birthDate}
        onChange={set("birthDate")}
        error={errors.birthDate}
        hint="Só maiores de 18 anos. Não aparece para ninguém."
      />
      <Field
        label="Senha"
        name="password"
        type={show ? "text" : "password"}
        autoComplete="new-password"
        value={form.password}
        onChange={set("password")}
        error={errors.password}
        hint="Mínimo de 8 caracteres, com letras e números."
        right={<PasswordToggle shown={show} onToggle={() => setShow(!show)} />}
      />
      <Field
        label="Confirmar senha"
        name="confirmPassword"
        type={show ? "text" : "password"}
        autoComplete="new-password"
        value={form.confirmPassword}
        onChange={set("confirmPassword")}
        error={errors.confirmPassword}
      />
      <TextArea label="Bio (opcional)" name="bio" maxLength={280} value={form.bio} onChange={set("bio")} error={errors.bio} placeholder="Conte algo sobre você" />
      <Button type="submit" loading={loading} className="mt-2">
        Criar conta
      </Button>
      <div className="my-1 flex items-center gap-3 text-xs text-muted">
        <span className="h-px flex-1 bg-line" /> ou <span className="h-px flex-1 bg-line" />
      </div>
      <GoogleButton />
      <p className="mt-3 text-center text-sm text-muted">
        Já tem conta?{" "}
        <Link href="/entrar" className="font-semibold text-pink">
          Entrar
        </Link>
      </p>
    </form>
  );
}
