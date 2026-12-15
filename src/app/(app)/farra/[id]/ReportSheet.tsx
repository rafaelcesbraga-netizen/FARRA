"use client";

import { Avatar } from "@/components/ui/Avatar";
import { Button } from "@/components/ui/Button";
import { friendlyError } from "@/lib/errors";
import { fmtPoints } from "@/lib/events";
import { createClient } from "@/lib/supabase/client";
import type { Activity, EventRule, MiniProfile } from "@/lib/types";
import { ChevronLeft } from "lucide-react";
import { useState } from "react";
import { Sheet } from "./Sheet";

type Kind = "ficou_casal" | "revogar";

const hhmm = (iso: string) => new Date(iso).toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit", timeZone: "America/Sao_Paulo" });

/** Denúncia: marcar que alguém ficou de casal ou pedir para revogar um ponto que não aconteceu. */
export function ReportSheet({
  eventId,
  people,
  activities,
  ruleById,
  multiplier,
  onClose,
  onSent,
}: {
  eventId: string;
  people: MiniProfile[];
  activities: Activity[];
  ruleById: Map<string, EventRule>;
  multiplier: number;
  onClose: () => void;
  onSent: (msg: string) => void;
}) {
  const [target, setTarget] = useState<MiniProfile | null>(null);
  const [kind, setKind] = useState<Kind | null>(null);
  const [pick, setPick] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  const casal = [...ruleById.values()].find((r) => r.activity_key === "ficar_casal");
  const casalPts = casal ? Number(casal.base_points) * multiplier : -30;
  const name = target ? target.first_name || target.username : "";
  const revocable = target
    ? activities.filter(
        (a) =>
          a.user_id === target.id &&
          ["valid", "confirmed"].includes(a.status) &&
          !a.is_private &&
          !a.reported_by &&
          !activities.some((x) => x.revokes_activity_id === a.id && x.status === "pending"),
      )
    : [];

  async function send() {
    if (!target || !kind) return;
    setBusy(true);
    setError("");
    const { error } = await createClient().rpc("report_activity", {
      p_event_id: eventId,
      p_target: target.id,
      p_kind: kind,
      p_client_id: crypto.randomUUID(),
      p_activity_id: kind === "revogar" ? pick : null,
    });
    setBusy(false);
    if (error) return setError(friendlyError(error));
    onSent(`Denúncia enviada. Basta 1 amigo confirmar; se 2 negarem, ela cai.`);
  }

  return (
    <Sheet title="Denúncia" onClose={onClose}>
      {!target ? (
        <>
          <p className="mb-4 text-sm text-muted">Quem você quer denunciar? A galera da farra decide: 1 confirmação vale, 2 negações derrubam (a pessoa denunciada pode negar).</p>
          <ul className="flex flex-col gap-2">
            {people.map((p) => (
              <li key={p.id}>
                <button type="button" onClick={() => setTarget(p)} className="flex w-full items-center gap-3 rounded-2xl bg-card px-3 py-2.5 text-left">
                  <Avatar path={p.avatar_path} name={p.first_name || p.username} size={36} />
                  <span className="font-medium">{p.first_name || p.username}</span>
                </button>
              </li>
            ))}
          </ul>
          {!people.length ? <p className="text-sm text-muted">Ainda não tem mais ninguém nesta farra.</p> : null}
        </>
      ) : (
        <>
          <button type="button" onClick={() => (setTarget(null), setKind(null), setPick(null))} className="-ml-1 mb-3 flex items-center gap-1 text-sm text-muted">
            <ChevronLeft className="size-4" /> {name}
          </button>
          <div className="flex flex-col gap-2">
            <Choice active={kind === "ficou_casal"} onClick={() => (setKind("ficou_casal"), setPick(null))} title="Ficou de casal" detail={`${fmtPoints(casalPts, true)} para ${name}`} />
            <Choice active={kind === "revogar"} onClick={() => setKind("revogar")} title="Revogar ponto" detail="Um registro que não aconteceu" />
          </div>

          {kind === "revogar" ? (
            <div className="mt-4">
              <p className="mb-2 text-sm font-semibold">Qual registro não aconteceu?</p>
              {revocable.length ? (
                <ul className="flex max-h-64 flex-col gap-1.5 overflow-y-auto">
                  {revocable.slice(0, 40).map((a) => {
                    const r = ruleById.get(a.rule_id);
                    const pts = r ? Number(r.base_points) * multiplier * Number(a.bonus_multiplier ?? 1) : 0;
                    return (
                      <li key={a.id}>
                        <button
                          type="button"
                          onClick={() => setPick(a.id)}
                          className={`flex w-full items-center gap-3 rounded-xl border px-3 py-2.5 text-left text-sm ${pick === a.id ? "border-pink bg-pink/10" : "border-line bg-card"}`}
                        >
                          <span className="w-11 text-xs tabular-nums text-muted">{hhmm(a.created_at)}</span>
                          <span className="min-w-0 flex-1 truncate">{r?.label ?? "Atividade"}</span>
                          {pts ? <span className={pts > 0 ? "text-plus" : "text-minus"}>{fmtPoints(pts, true)}</span> : null}
                        </button>
                      </li>
                    );
                  })}
                </ul>
              ) : (
                <p className="text-sm text-muted">{name} não tem nenhum registro que dê para revogar.</p>
              )}
            </div>
          ) : null}

          {error ? <p className="mt-3 text-sm text-minus">{error}</p> : null}
          <Button className="mt-5 w-full" disabled={!kind || (kind === "revogar" && !pick) || busy} onClick={send}>
            {busy ? "Enviando…" : "Enviar denúncia"}
          </Button>
        </>
      )}
    </Sheet>
  );
}

function Choice({ active, onClick, title, detail }: { active: boolean; onClick: () => void; title: string; detail: string }) {
  return (
    <button type="button" onClick={onClick} className={`rounded-2xl border px-4 py-3 text-left ${active ? "border-pink bg-pink/10" : "border-line bg-card"}`}>
      <span className="block font-semibold">{title}</span>
      <span className="block text-xs text-muted">{detail}</span>
    </button>
  );
}
