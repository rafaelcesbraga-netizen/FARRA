"use client";

import { usernameHint, useUsernameCheck } from "@/components/auth/useUsernameCheck";
import { Button } from "@/components/ui/Button";
import { Field, FormMessage } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import type { Profile } from "@/lib/types";
import { completeProfileSchema, fieldErrors } from "@/lib/validation";
import { useRouter } from "next/navigation";
import { useState } from "react";

export function CompleteProfileForm({ profile }: { profile: Profile }) {
  const router = useRouter();
  const [form, setForm] = useState({ firstName: profile.first_name, lastName: profile.last_name, username: profile.username, birthDate: "" });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);
  const state = useUsernameCheck(form.username, profile.username);

  return (
    <form
      className="mt-8 flex flex-col gap-4"
      noValidate
      onSubmit={async (e) => {
        e.preventDefault();
        const parsed = completeProfileSchema.safeParse(form);
        if (!parsed.success) return setErrors(fieldErrors(parsed.error));
        if (state === "taken") return setErrors({ username: "Já está em uso" });
        setLoading(true);
        const d = parsed.data;
        const { error } = await createClient()
          .from("profiles")
          .update({ first_name: d.firstName, last_name: d.lastName, username: d.username, birth_date: d.birthDate })
          .eq("id", profile.id);
        setLoading(false);
        if (error) return setError(friendlyError(error));
        router.replace("/inicio");
        router.refresh();
      }}
    >
      {error ? <FormMessage>{error}</FormMessage> : null}
      <div className="grid grid-cols-2 gap-3">
        <Field label="Nome" name="firstName" value={form.firstName} onChange={(e) => setForm({ ...form, firstName: e.target.value })} error={errors.firstName} />
        <Field label="Sobrenome" name="lastName" value={form.lastName} onChange={(e) => setForm({ ...form, lastName: e.target.value })} error={errors.lastName} />
      </div>
      <Field
        label="Nome de usuário"
        name="username"
        autoCapitalize="none"
        value={form.username}
        onChange={(e) => setForm({ ...form, username: e.target.value })}
        error={errors.username || (state === "taken" ? "Já está em uso" : undefined)}
        hint={<span className={state === "available" ? "text-plus" : ""}>{usernameHint(state)}</span>}
      />
      <Field
        label="Data de nascimento"
        name="birthDate"
        type="date"
        value={form.birthDate}
        onChange={(e) => setForm({ ...form, birthDate: e.target.value })}
        error={errors.birthDate}
        hint="Só maiores de 18 anos. Não aparece para ninguém e não pode ser mudada depois."
      />
      <Button type="submit" loading={loading} className="mt-2">
        Continuar
      </Button>
    </form>
  );
}
