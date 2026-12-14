"use client";

import { Avatar } from "@/components/ui/Avatar";
import { Button } from "@/components/ui/Button";
import { Field, FormMessage, TextArea } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { EVENT_TYPES, toLocalInput } from "@/lib/events";
import { createClient } from "@/lib/supabase/client";
import type { MiniProfile } from "@/lib/types";
import { eventSchema, fieldErrors } from "@/lib/validation";
import { Check, Sparkles } from "lucide-react";
import { useRouter } from "next/navigation";
import { useMemo, useState } from "react";

export type GroupOption = { id: string; name: string; members: MiniProfile[] };

const QUICK_HOURS = [2, 4, 6, 8];

export function NewEventForm({ groups, me, initialGroup }: { groups: GroupOption[]; me: string; initialGroup: string }) {
  const router = useRouter();
  const [groupId, setGroupId] = useState(initialGroup);
  const [name, setName] = useState("");
  const [eventType, setEventType] = useState("festa");
  const [loadedAt] = useState(() => Date.now());
  const [startsAt, setStartsAt] = useState(() => toLocalInput(new Date()));
  const [endsAt, setEndsAt] = useState("");
  const [location, setLocation] = useState("");
  const [description, setDescription] = useState("");
  const [picked, setPicked] = useState<Record<string, boolean>>({});
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [error, setError] = useState("");
  const [loading, setLoading] = useState(false);

  const group = groups.find((g) => g.id === groupId)!;
  const others = useMemo(() => group.members.filter((m) => m.id !== me), [group, me]);
  const pickedIds = others.filter((m) => picked[m.id]).map((m) => m.id);
  const isPast = new Date(startsAt).getTime() < loadedAt - 6 * 3600000;

  async function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    setError("");
    const parsed = eventSchema.safeParse({ groupId, name, eventType, startsAt, endsAt, location, description });
    if (!parsed.success) return setErrors(fieldErrors(parsed.error));
    setLoading(true);
    const supabase = createClient();
    const id = crypto.randomUUID();
    const d = parsed.data;
    const { error } = await supabase.from("events").insert({
      id,
      group_id: d.groupId,
      name: d.name,
      event_type: d.eventType,
      starts_at: new Date(d.startsAt).toISOString(),
      ends_at: new Date(d.endsAt).toISOString(),
      location: d.location || null,
      description: d.description || null,
    });
    if (error) {
      setLoading(false);
      if (error.message?.includes("ends_at"))
        return setError("O banco ainda não tem o horário de término. Rode o arquivo supabase/atualizar_horario_fim.sql no Supabase e tente de novo.");
      return setError(friendlyError(error));
    }
    if (pickedIds.length) {
      const { error: pErr } = await supabase.from("event_participants").insert(pickedIds.map((user_id) => ({ event_id: id, user_id })));
      if (pErr) setError(`Farra criada, mas não deu para adicionar todos: ${friendlyError(pErr)}`);
    }
    if ("vibrate" in navigator) navigator.vibrate?.(20);
    router.replace(`/farra/${id}`);
    router.refresh();
  }

  return (
    <form onSubmit={onSubmit} className="flex flex-col gap-5 px-4 pb-10" noValidate>
      {error ? <FormMessage>{error}</FormMessage> : null}

      {groups.length > 1 ? (
        <label className="block">
          <span className="mb-1.5 block text-sm font-medium text-muted">Grupo</span>
          <select
            value={groupId}
            onChange={(e) => {
              setGroupId(e.target.value);
              setPicked({});
            }}
            className="h-13 min-h-[52px] w-full rounded-2xl border border-line bg-bg-2 px-4 text-base outline-none focus:border-pink"
          >
            {groups.map((g) => (
              <option key={g.id} value={g.id}>
                {g.name}
              </option>
            ))}
          </select>
        </label>
      ) : (
        <p className="text-sm text-muted">
          Grupo: <span className="font-semibold text-text">{group.name}</span>
        </p>
      )}

      <Field label="Nome da farra" name="name" maxLength={80} placeholder="Ex.: Festa de sábado" value={name} onChange={(e) => setName(e.target.value)} error={errors.name} />

      <fieldset>
        <legend className="mb-2 text-sm font-medium text-muted">Tipo</legend>
        <div className="flex flex-wrap gap-2">
          {EVENT_TYPES.map((t) => (
            <button
              key={t.value}
              type="button"
              aria-pressed={eventType === t.value}
              onClick={() => setEventType(t.value)}
              className={`rounded-full border px-4 py-2 text-sm transition ${eventType === t.value ? "border-pink bg-pink/10 text-pink" : "border-line text-muted"}`}
            >
              {t.label}
            </button>
          ))}
        </div>
      </fieldset>

      <Field
        label="Começou em"
        name="startsAt"
        type="datetime-local"
        value={startsAt}
        max={toLocalInput(new Date(loadedAt + 3600000))}
        onChange={(e) => setStartsAt(e.target.value)}
        error={errors.startsAt}
        hint={isPast ? "Registrando uma farra que já aconteceu. Lembre de encerrar depois de lançar tudo." : "Pode mudar para registrar uma farra que já passou."}
      />
      <div>
        <Field
          label="Acaba às"
          name="endsAt"
          type="datetime-local"
          value={endsAt}
          min={toLocalInput(new Date(loadedAt + 10 * 60000))}
          onChange={(e) => setEndsAt(e.target.value)}
          error={errors.endsAt}
          hint="Nesse horário a farra encerra sozinha e ninguém registra mais nada."
        />
        <div className="mt-2 flex flex-wrap gap-2">
          {QUICK_HOURS.map((h) => (
            <button
              key={h}
              type="button"
              onClick={() => setEndsAt(toLocalInput(new Date(Math.max(Date.now(), new Date(startsAt).getTime() || 0) + h * 3600000)))}
              className="rounded-full border border-line px-3 py-1.5 text-sm text-muted transition hover:border-pink hover:text-pink"
            >
              +{h}h
            </button>
          ))}
        </div>
      </div>
      <Field label="Local (opcional)" name="location" maxLength={120} placeholder="Ex.: casa do Bruno" value={location} onChange={(e) => setLocation(e.target.value)} />

      {others.length ? (
        <fieldset>
          <legend className="mb-2 flex w-full items-center justify-between text-sm font-medium text-muted">
            <span>Quem está junto?</span>
            <button
              type="button"
              className="text-pink"
              onClick={() => setPicked(pickedIds.length === others.length ? {} : Object.fromEntries(others.map((m) => [m.id, true])))}
            >
              {pickedIds.length === others.length ? "Limpar" : "Todos"}
            </button>
          </legend>
          <ul className="flex flex-col gap-1.5">
            {others.map((m) => {
              const n = [m.first_name, m.last_name].filter(Boolean).join(" ") || m.username;
              const on = Boolean(picked[m.id]);
              return (
                <li key={m.id}>
                  <button
                    type="button"
                    aria-pressed={on}
                    onClick={() => setPicked((s) => ({ ...s, [m.id]: !on }))}
                    className={`flex w-full items-center gap-3 rounded-2xl border px-3 py-2 text-left transition ${on ? "border-pink/60 bg-pink/5" : "border-line bg-card"}`}
                  >
                    <Avatar path={m.avatar_path} name={n} size={36} />
                    <span className="flex-1 truncate">{n}</span>
                    <span className={`flex size-6 items-center justify-center rounded-full ${on ? "bg-pink text-bg" : "border border-line"}`}>
                      {on ? <Check className="size-4" /> : null}
                    </span>
                  </button>
                </li>
              );
            })}
          </ul>
          <p className="mt-2 text-xs text-muted">Quem não for marcado ainda pode entrar depois pela própria farra.</p>
        </fieldset>
      ) : null}

      <TextArea label="Descrição (opcional)" name="description" maxLength={1000} value={description} onChange={(e) => setDescription(e.target.value)} />

      <Button type="submit" loading={loading} className="h-16 text-lg">
        <Sparkles className="size-5" /> COMEÇAR A NOITE
      </Button>
    </form>
  );
}
