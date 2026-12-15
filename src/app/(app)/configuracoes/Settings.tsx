"use client";

import { PushSettings } from "@/components/app/PushSettings";
import { PasswordToggle } from "@/components/auth/PasswordToggle";
import { usernameHint, useUsernameCheck } from "@/components/auth/useUsernameCheck";
import { Button } from "@/components/ui/Button";
import { Field, FormMessage } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import { fieldErrors, newPasswordSchema, normalizeUsername, USERNAME_RE } from "@/lib/validation";
import { LogOut } from "lucide-react";
import { useRouter } from "next/navigation";
import { useState, type ReactNode } from "react";

type Prefs = Record<string, boolean | string> | null;

const NOTIFY: [string, string][] = [
  ["notify_ranking", "Mudanças no ranking"],
  ["notify_events", "Amigos começando farras"],
  ["notify_confirmations", "Pedidos de confirmação"],
  ["notify_photos", "Fotos novas"],
  ["notify_achievements", "Conquistas desbloqueadas"],
  ["notify_invites", "Convites para grupos"],
];

const VIS = [
  ["groups", "Meus grupos"],
  ["friends", "Só amigos"],
  ["only_me", "Só eu"],
] as const;

export function Settings({ userId, email, username, prefs, privacy }: { userId: string; email: string; username: string; prefs: Prefs; privacy: Prefs }) {
  return (
    <div className="flex flex-col gap-6 px-4 pb-12">
      <Section title="Conta">
        <p className="text-sm text-muted">
          E-mail: <span className="text-text">{email || "—"}</span>
        </p>
        <UsernameForm userId={userId} current={username} />
        <PasswordForm />
      </Section>
      <Section title="Notificações">
        <PushSettings userId={userId} />
        <PrefToggles table="user_preferences" userId={userId} initial={prefs} items={NOTIFY} />
        <p className="text-xs text-muted">As notificações nunca mostram detalhes íntimos na tela de bloqueio.</p>
      </Section>
      <Section title="Privacidade">
        <PrivacyForm userId={userId} initial={privacy} />
      </Section>
      <Section title="Acessibilidade">
        <PrefToggles
          table="user_preferences"
          userId={userId}
          initial={prefs}
          items={[
            ["reduce_motion", "Reduzir animações"],
            ["haptics", "Vibração ao registrar"],
          ]}
        />
      </Section>
      <form action="/auth/sair" method="post">
        <Button variant="secondary" className="w-full" type="submit">
          <LogOut className="size-5" /> Sair da conta
        </Button>
      </form>
      <DeleteAccount userId={userId} />
    </div>
  );
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="flex flex-col gap-4 rounded-[var(--radius-card)] bg-card p-5">
      <h2 className="text-lg font-bold">{title}</h2>
      {children}
    </section>
  );
}

function UsernameForm({ userId, current }: { userId: string; current: string }) {
  const router = useRouter();
  const [value, setValue] = useState(current);
  const [saved, setSaved] = useState(current);
  const [msg, setMsg] = useState<{ kind: "error" | "success"; text: string } | null>(null);
  const [loading, setLoading] = useState(false);
  const state = useUsernameCheck(value, saved);
  const u = normalizeUsername(value);

  return (
    <form
      className="flex flex-col gap-3"
      onSubmit={async (e) => {
        e.preventDefault();
        if (!USERNAME_RE.test(u) || state === "taken") return;
        setLoading(true);
        const { error } = await createClient().from("profiles").update({ username: u }).eq("id", userId);
        setLoading(false);
        if (error) return setMsg({ kind: "error", text: friendlyError(error) });
        setSaved(u);
        setMsg({ kind: "success", text: "Nome de usuário alterado." });
        router.refresh();
      }}
    >
      <Field
        label="Nome de usuário"
        name="username"
        autoCapitalize="none"
        value={value}
        onChange={(e) => setValue(e.target.value)}
        error={state === "taken" ? "Já está em uso" : undefined}
        hint={<span className={state === "available" ? "text-plus" : ""}>{u === saved ? `@${saved}` : usernameHint(state)}</span>}
      />
      {msg ? <FormMessage kind={msg.kind}>{msg.text}</FormMessage> : null}
      {u !== saved ? (
        <Button type="submit" variant="secondary" loading={loading} disabled={state !== "available"}>
          Salvar nome de usuário
        </Button>
      ) : null}
    </form>
  );
}

function PasswordForm() {
  const [open, setOpen] = useState(false);
  const [form, setForm] = useState({ password: "", confirmPassword: "" });
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [msg, setMsg] = useState<{ kind: "error" | "success"; text: string } | null>(null);
  const [loading, setLoading] = useState(false);
  const [show, setShow] = useState(false);

  if (!open) {
    return (
      <>
        {msg ? <FormMessage kind={msg.kind}>{msg.text}</FormMessage> : null}
        <Button variant="secondary" type="button" onClick={() => setOpen(true)}>
          Alterar senha
        </Button>
      </>
    );
  }
  return (
    <form
      className="flex flex-col gap-3"
      noValidate
      onSubmit={async (e) => {
        e.preventDefault();
        const parsed = newPasswordSchema.safeParse(form);
        if (!parsed.success) return setErrors(fieldErrors(parsed.error));
        setLoading(true);
        const { error } = await createClient().auth.updateUser({ password: parsed.data.password });
        setLoading(false);
        if (error) return setMsg({ kind: "error", text: friendlyError(error) });
        setForm({ password: "", confirmPassword: "" });
        setOpen(false);
        setMsg({ kind: "success", text: "Senha alterada." });
      }}
    >
      {msg ? <FormMessage kind={msg.kind}>{msg.text}</FormMessage> : null}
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
      <div className="grid grid-cols-2 gap-3">
        <Button type="button" variant="secondary" onClick={() => setOpen(false)}>
          Cancelar
        </Button>
        <Button type="submit" loading={loading}>
          Salvar
        </Button>
      </div>
    </form>
  );
}

function Toggle({ label, checked, onChange }: { label: string; checked: boolean; onChange: (v: boolean) => void }) {
  return (
    <label className="flex cursor-pointer items-center justify-between gap-4 py-1">
      <span className="text-[15px]">{label}</span>
      <button
        type="button"
        role="switch"
        aria-checked={checked}
        onClick={() => onChange(!checked)}
        className={`relative h-7 w-12 shrink-0 rounded-full transition ${checked ? "bg-pink" : "bg-line"}`}
      >
        <span className={`absolute top-0.5 size-6 rounded-full bg-white shadow transition-all ${checked ? "left-[22px]" : "left-0.5"}`} />
      </button>
    </label>
  );
}

function PrefToggles({ table, userId, initial, items }: { table: string; userId: string; initial: Prefs; items: [string, string][] }) {
  const [values, setValues] = useState<Record<string, boolean>>(() =>
    Object.fromEntries(items.map(([k]) => [k, Boolean(initial?.[k] ?? true)])),
  );
  const [error, setError] = useState("");
  return (
    <div className="flex flex-col gap-2">
      {items.map(([key, label]) => (
        <Toggle
          key={key}
          label={label}
          checked={values[key]}
          onChange={async (v) => {
            setValues((s) => ({ ...s, [key]: v }));
            const { error } = await createClient().from(table).update({ [key]: v }).eq("user_id", userId);
            if (error) {
              setValues((s) => ({ ...s, [key]: !v }));
              setError(friendlyError(error));
            } else setError("");
          }}
        />
      ))}
      {error ? <p className="text-sm text-minus">{error}</p> : null}
    </div>
  );
}

function PrivacyForm({ userId, initial }: { userId: string; initial: Prefs }) {
  const [stats, setStats] = useState(String(initial?.stats_visibility ?? "groups"));
  const [profile, setProfile] = useState(String(initial?.profile_visibility ?? "groups"));
  const [error, setError] = useState("");

  async function save(col: string, v: string | boolean, undo: () => void) {
    const { error } = await createClient().from("privacy_settings").update({ [col]: v }).eq("user_id", userId);
    if (error) {
      undo();
      setError(friendlyError(error));
    } else setError("");
  }

  const select = (label: string, value: string, set: (v: string) => void, col: string) => (
    <label className="flex items-center justify-between gap-4">
      <span className="text-[15px]">{label}</span>
      <select
        value={value}
        onChange={(e) => {
          const prev = value;
          set(e.target.value);
          save(col, e.target.value, () => set(prev));
        }}
        className="rounded-xl border border-line bg-bg-2 px-3 py-2 text-sm"
      >
        {VIS.map(([v, l]) => (
          <option key={v} value={v}>
            {l}
          </option>
        ))}
      </select>
    </label>
  );

  return (
    <div className="flex flex-col gap-3">
      {select("Quem vê minhas estatísticas", stats, setStats, "stats_visibility")}
      {select("Quem vê meu perfil", profile, setProfile, "profile_visibility")}
      <PrefToggles table="privacy_settings" userId={userId} initial={initial} items={[["allow_photo_sharing", "Permitir fotos em que apareço"]]} />
      {error ? <p className="text-sm text-minus">{error}</p> : null}
    </div>
  );
}

function DeleteAccount({ userId }: { userId: string }) {
  const [open, setOpen] = useState(false);
  const [typed, setTyped] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");

  async function remove() {
    setLoading(true);
    setError("");
    const supabase = createClient();
    try {
      // apaga as imagens do perfil antes de apagar a conta
      const { data: files } = await supabase.storage.from("avatars").list(userId, { limit: 1000 });
      if (files?.length) await supabase.storage.from("avatars").remove(files.map((f) => `${userId}/${f.name}`));
      const { error } = await supabase.rpc("delete_my_account");
      if (error) throw error;
      await supabase.auth.signOut();
      // recarrega tudo para limpar a sessão da memória
      // eslint-disable-next-line @next/next/no-location-assign-relative-destination
      window.location.href = "/";
    } catch (err) {
      setError(friendlyError(err));
      setLoading(false);
    }
  }

  if (!open) {
    return (
      <button type="button" onClick={() => setOpen(true)} className="text-sm text-muted hover:text-minus">
        Excluir minha conta
      </button>
    );
  }
  return (
    <section className="flex flex-col gap-3 rounded-[var(--radius-card)] border border-minus/30 bg-minus/5 p-5">
      <h2 className="font-bold text-minus">Excluir conta para sempre</h2>
      <p className="text-sm text-muted">
        Apaga seu perfil, fotos, pontos e participações. Grupos que você criou passam para outro membro. Não dá para desfazer.
      </p>
      <Field label='Digite "EXCLUIR" para confirmar' name="confirm" value={typed} onChange={(e) => setTyped(e.target.value)} autoCapitalize="characters" />
      {error ? <FormMessage>{error}</FormMessage> : null}
      <div className="grid grid-cols-2 gap-3">
        <Button type="button" variant="secondary" onClick={() => setOpen(false)}>
          Cancelar
        </Button>
        <Button type="button" variant="danger" loading={loading} disabled={typed.trim().toUpperCase() !== "EXCLUIR"} onClick={remove}>
          Excluir
        </Button>
      </div>
    </section>
  );
}
