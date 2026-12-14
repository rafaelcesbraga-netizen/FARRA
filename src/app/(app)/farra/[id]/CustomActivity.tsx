"use client";

import { Button } from "@/components/ui/Button";
import { Field } from "@/components/ui/Field";
import { friendlyError } from "@/lib/errors";
import { fmtPoints } from "@/lib/events";
import { createClient } from "@/lib/supabase/client";
import { activityKeyFrom, customActivitySchema, fieldErrors } from "@/lib/validation";
import { useState } from "react";
import { Sheet } from "./Sheet";

export function CustomActivity({
  eventId,
  multiplier,
  existing,
  onClose,
  onCreated,
}: {
  eventId: string;
  multiplier: number;
  existing: string[];
  onClose: () => void;
  onCreated: () => void;
}) {
  const [label, setLabel] = useState("");
  const [points, setPoints] = useState(1);
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  async function create() {
    const parsed = customActivitySchema.safeParse({ label, points });
    if (!parsed.success) return setErrors(fieldErrors(parsed.error));
    let key = activityKeyFrom(parsed.data.label);
    for (let i = 2; existing.includes(key); i++) key = `${activityKeyFrom(parsed.data.label).slice(0, 36)}_${i}`;
    setBusy(true);
    const { error } = await createClient()
      .from("event_rules")
      .insert({ event_id: eventId, activity_key: key, label: parsed.data.label, base_points: parsed.data.points, is_custom: true, requires_confirmation: true, sort_order: 50 });
    setBusy(false);
    if (error) return setError(friendlyError(error));
    onCreated();
  }

  return (
    <Sheet title="Atividade personalizada" onClose={onClose}>
      <div className="flex flex-col gap-4">
        <Field label="Nome" name="label" maxLength={40} placeholder="Ex.: Ganhar no karaokê" value={label} onChange={(e) => setLabel(e.target.value)} error={errors.label} />
        <div>
          <p className="mb-2 text-sm font-medium text-muted">Pontos-base (de -10 a +10)</p>
          <div className="flex items-center gap-3">
            <input type="range" min={-10} max={10} step={0.5} value={points} onChange={(e) => setPoints(Number(e.target.value))} className="flex-1 accent-[#FFB6D5]" aria-label="Pontos" />
            <span className={`w-20 text-right font-bold tabular-nums ${points > 0 ? "text-plus" : points < 0 ? "text-minus" : "text-muted"}`}>{fmtPoints(points * multiplier, true)}</span>
          </div>
          <p className="mt-1 text-xs text-muted">Com o multiplicador {multiplier}x. Vale só nesta farra e precisa de confirmação de um amigo.</p>
        </div>
        {error ? <p className="text-sm text-minus">{error}</p> : null}
        <Button onClick={create} loading={busy}>
          Criar
        </Button>
      </div>
    </Sheet>
  );
}
