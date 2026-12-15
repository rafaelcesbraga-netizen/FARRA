"use client";

import { useConfirm } from "@/components/ui/useConfirm";
import { Avatar } from "@/components/ui/Avatar";
import { Button } from "@/components/ui/Button";
import { friendlyError } from "@/lib/errors";
import { ACTIVITY_STATUS_LABEL, clockLabel, durationLabel, eventTypeLabel, fmtPoints, remainingLabel, toLocalInput } from "@/lib/events";
import { endTimeError } from "@/lib/validation";
import { enqueue, flushQueue, isNetworkError, readQueue } from "@/lib/offlineQueue";
import { createClient } from "@/lib/supabase/client";
import { isChallengeRule, liveSurprise } from "@/lib/surprises";
import type { Activity, EventRule, FarraEvent, MiniProfile, RankingRow, Surprise } from "@/lib/types";
import { useAutoAnimate } from "@formkit/auto-animate/react";
import { ChevronLeft, Clock, CloudOff, Crown, Flag, HeartHandshake, Lock, Plus, Trophy, Undo2, Users, Zap } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { ConfirmList } from "./ConfirmList";
import { CustomActivity } from "./CustomActivity";
import { Gallery } from "./Gallery";
import { HelpSheet } from "./HelpSheet";
import { ReportSheet } from "./ReportSheet";
import { SurpriseCard } from "./SurpriseCard";

const PODIUM = ["#FFD700", "#C0C0C0", "#CD7F32"];
// Beijou / Tomou fora / Beijou nave só aparecem como resultado de "Chegar em alguém";
// "Ficar de casal" vem por denúncia de um amigo
const RESULT_KEYS = ["beijo", "fora", "momento_especial"];
const RESULT_LABEL: Record<string, string> = { beijo: "Beijou", fora: "Tomou fora", momento_especial: "Beijou nave" };
const HIDDEN_FROM_GRID = [...RESULT_KEYS, "ficar_casal"];
type Toast = { text: string; tone: "plus" | "minus" | "neutral" | "error"; undoId?: string };

const nameOf = (p: Pick<MiniProfile, "first_name" | "last_name" | "username"> | undefined) =>
  p ? [p.first_name, p.last_name].filter(Boolean).join(" ") || p.username : "Alguém";

export function FarraLive(props: {
  event: FarraEvent;
  groupName: string;
  me: string;
  isAdult: boolean;
  canManage: boolean;
  initialRules: EventRule[];
  initialParticipants: MiniProfile[];
  initialActivities: Activity[];
  initialRanking: RankingRow[];
  haptics: boolean;
  reduceMotion: boolean;
}) {
  const { me, canManage, groupName, haptics } = props;
  const router = useRouter();
  const supabase = createClient();
  const [event, setEvent] = useState(props.event);
  const [rules, setRules] = useState(props.initialRules);
  const [participants, setParticipants] = useState(props.initialParticipants);
  const [activities, setActivities] = useState(props.initialActivities);
  const [ranking, setRanking] = useState(props.initialRanking);
  const [surprises, setSurprises] = useState<Surprise[]>([]);
  const [voted, setVoted] = useState<Set<string>>(() => new Set());
  const [claiming, setClaiming] = useState(false);
  const [toast, setToast] = useState<Toast | null>(null);
  const [confirm, confirmUi] = useConfirm();
  const [pendingOffline, setPendingOffline] = useState(0);
  const [helpOpen, setHelpOpen] = useState(false);
  const [reportOpen, setReportOpen] = useState(false);
  const [customOpen, setCustomOpen] = useState(false);
  const [now, setNow] = useState(() => Date.now());
  const [rankRef] = useAutoAnimate<HTMLOListElement>({ duration: props.reduceMotion ? 0 : 350 });
  const toastTimer = useRef<ReturnType<typeof setTimeout>>(undefined);

  const endMs = event.ends_at ? new Date(event.ends_at).getTime() : null;
  // passou do horário de término: a tela já trata como encerrada, mesmo antes do banco marcar
  const active = event.status === "active" && (endMs === null || endMs > now);
  const [editEnd, setEditEnd] = useState<string | null>(null);
  const [endError, setEndError] = useState("");
  const isParticipant = participants.some((p) => p.id === me);
  const ruleById = useMemo(() => new Map(rules.map((r) => [r.id, r])), [rules]);
  const personById = useMemo(() => new Map(participants.map((p) => [p.id, p])), [participants]);
  const myRow = ranking.find((r) => r.user_id === me);
  const leader = ranking[0];

  const showToast = useCallback((t: Toast) => {
    clearTimeout(toastTimer.current);
    setToast(t);
    toastTimer.current = setTimeout(() => setToast(null), t.undoId ? 5000 : 3000);
  }, []);

  // ---------- recarregar dados (tempo real) ----------
  const refresh = useCallback(async () => {
    const [ev, rk, acts, parts, rl, sp, vt] = await Promise.all([
      supabase.from("events").select("*").eq("id", event.id).single<FarraEvent>(),
      supabase.rpc("event_ranking", { p_event_id: event.id }),
      supabase.from("activities").select("*").eq("event_id", event.id).order("created_at", { ascending: false }).limit(200),
      supabase.from("event_participants").select("profile:profiles(id, username, first_name, last_name, avatar_path)").eq("event_id", event.id),
      supabase.from("event_rules").select("*").eq("event_id", event.id).order("sort_order"),
      supabase.from("event_surprises").select("*").eq("event_id", event.id).order("started_at", { ascending: false }),
      supabase.from("activity_confirmations").select("activity_id, activity:activities!inner(event_id)").eq("confirmer_id", me).eq("activity.event_id", event.id),
    ]);
    if (ev.data) setEvent(ev.data);
    if (rk.data) setRanking(rk.data as RankingRow[]);
    if (acts.data) setActivities(acts.data as Activity[]);
    if (parts.data)
      setParticipants(
        (parts.data as unknown as { profile: MiniProfile | null }[]).map((p) => p.profile).filter((p): p is MiniProfile => Boolean(p)),
      );
    if (rl.data) setRules(rl.data as EventRule[]);
    if (sp.data) setSurprises(sp.data as Surprise[]);
    if (vt.data) setVoted(new Set((vt.data as { activity_id: string }[]).map((v) => v.activity_id)));
  }, [supabase, event.id, me]);

  useEffect(() => {
    let t: ReturnType<typeof setTimeout>;
    const soon = () => {
      clearTimeout(t);
      t = setTimeout(refresh, 250);
    };
    const filter = `event_id=eq.${event.id}`;
    const channel = supabase
      .channel(`farra:${event.id}`)
      .on("postgres_changes", { event: "*", schema: "public", table: "activities", filter }, soon)
      .on("postgres_changes", { event: "*", schema: "public", table: "score_transactions", filter }, soon)
      .on("postgres_changes", { event: "*", schema: "public", table: "event_participants", filter }, soon)
      .on("postgres_changes", { event: "UPDATE", schema: "public", table: "events", filter: `id=eq.${event.id}` }, soon)
      .on("postgres_changes", { event: "*", schema: "public", table: "event_surprises", filter }, soon)
      .subscribe();
    const onVisible = () => document.visibilityState === "visible" && refresh();
    document.addEventListener("visibilitychange", onVisible);
    const tick = setInterval(() => setNow(Date.now()), 30000);
    return () => {
      clearTimeout(t);
      clearInterval(tick);
      document.removeEventListener("visibilitychange", onVisible);
      supabase.removeChannel(channel);
    };
  }, [supabase, event.id, refresh]);

  // desafios surpresa e ponto em dobro: o banco sorteia e liga; o app dá o empurrão enquanto está aberto
  const eventActive = event.status === "active";
  useEffect(() => {
    if (!eventActive) return;
    let stop = false;
    const run = async () => {
      if (document.visibilityState !== "visible") return;
      await supabase.rpc("run_surprises", { p_event_id: event.id });
      if (!stop) refresh();
    };
    const first = setTimeout(run, 0);
    const t = setInterval(run, 30000);
    return () => {
      stop = true;
      clearTimeout(first);
      clearInterval(t);
    };
  }, [supabase, event.id, eventActive, refresh]);

  // encerra sozinha no horário marcado
  useEffect(() => {
    if (event.status !== "active" || endMs === null) return;
    const close = async () => {
      setNow(Date.now());
      await supabase.rpc("close_expired_events");
      refresh();
    };
    const wait = endMs - Date.now();
    if (wait <= 0) {
      close();
      return;
    }
    const t = setTimeout(close, Math.min(wait + 1000, 2 ** 31 - 1));
    return () => clearTimeout(t);
  }, [supabase, event.status, endMs, refresh]);

  async function saveEnd() {
    if (!editEnd) return;
    const ms = new Date(editEnd).getTime();
    const msg = endTimeError(new Date(event.starts_at).getTime(), ms);
    if (msg) return setEndError(msg);
    const { error } = await supabase.from("events").update({ ends_at: new Date(ms).toISOString() }).eq("id", event.id);
    if (error) return setEndError(friendlyError(error));
    setEditEnd(null);
    setEndError("");
    showToast({ text: `Agora a farra acaba às ${clockLabel(new Date(ms).toISOString())}`, tone: "neutral" });
    refresh();
  }

  // ---------- fila offline ----------
  const flush = useCallback(async () => {
    if (!readQueue(localStorage).length) return;
    const r = await flushQueue(localStorage, async (item) => {
      const { error } = await supabase.rpc("log_activity", {
        p_event_id: item.event_id,
        p_activity_key: item.activity_key,
        p_client_id: item.client_id,
        p_note: item.note,
      });
      if (!error) return "ok";
      return isNetworkError(error) ? "retry" : "drop";
    });
    setPendingOffline(r.remaining);
    if (r.sent) {
      showToast({ text: `${r.sent} ${r.sent === 1 ? "registro enviado" : "registros enviados"} depois da reconexão`, tone: "neutral" });
      refresh();
    }
    if (r.dropped) showToast({ text: `${r.dropped} registro(s) offline não puderam ser salvos (farra encerrada?)`, tone: "error" });
  }, [supabase, refresh, showToast]);

  useEffect(() => {
    const kickoff = setTimeout(flush, 0);
    window.addEventListener("online", flush);
    return () => {
      clearTimeout(kickoff);
      window.removeEventListener("online", flush);
    };
  }, [flush]);

  // ---------- ações ----------
  function buzz() {
    if (haptics && "vibrate" in navigator) navigator.vibrate?.(15);
  }

  async function log(rule: EventRule) {
    buzz();
    const clientId = crypto.randomUUID();
    const points = Number(rule.base_points) * Number(event.score_multiplier);
    const queue = () => {
      enqueue(localStorage, { client_id: clientId, event_id: event.id, activity_key: rule.activity_key, note: null, queued_at: Date.now() });
      setPendingOffline(readQueue(localStorage).length);
      showToast({ text: `Sem internet: "${rule.label}" fica salvo e envia quando a conexão voltar`, tone: "neutral" });
    };
    if (!navigator.onLine) return queue();
    // resposta imediata no toque; o resultado real substitui este aviso em seguida
    showToast({ text: `${rule.label}: registrando…`, tone: "neutral" });
    const { data, error } = await supabase.rpc("log_activity", { p_event_id: event.id, p_activity_key: rule.activity_key, p_client_id: clientId });
    if (error) {
      if (isNetworkError(error)) return queue();
      return showToast({ text: friendlyError(error), tone: "error" });
    }
    const act = data as Activity;
    setActivities((s) => [act, ...s.filter((a) => a.id !== act.id)]);
    showToast({
      text:
        act.status === "pending"
          ? `${rule.label}${Number(act.bonus_multiplier ?? 1) > 1 ? " em dobro" : ""}: aguardando um amigo confirmar`
          : points
            ? `${rule.label} ${fmtPoints(points, true)}`
            : `${rule.label} registrado`,
      tone: act.status === "pending" || !points ? "neutral" : points > 0 ? "plus" : "minus",
      undoId: act.id,
    });
    refresh();
  }

  async function claim(s: Surprise) {
    buzz();
    setClaiming(true);
    const { error } = await supabase.rpc("claim_surprise", { p_surprise_id: s.id, p_client_id: crypto.randomUUID() });
    setClaiming(false);
    if (error) return showToast({ text: friendlyError(error), tone: "error" });
    showToast({ text: "Boa! O tempo pausou até um amigo confirmar", tone: "neutral" });
    refresh();
  }

  async function undo(activityId: string) {
    buzz();
    const { error } = await supabase.rpc("undo_activity", { p_activity_id: activityId });
    if (error) return showToast({ text: friendlyError(error), tone: "error" });
    showToast({ text: "Registro desfeito", tone: "neutral" });
    refresh();
  }

  async function join() {
    const { error } = await supabase.from("event_participants").insert({ event_id: event.id, user_id: me });
    if (error) return showToast({ text: friendlyError(error), tone: "error" });
    refresh();
  }

  async function endFarra() {
    if (!(await confirm({ title: "Encerrar a farra?", text: "Depois disso ninguém registra mais nada nela. O ranking final fica guardado.", confirmLabel: "Encerrar farra", danger: true }))) return;
    const { error } = await supabase.from("events").update({ status: "ended" }).eq("id", event.id);
    if (error) return showToast({ text: friendlyError(error), tone: "error" });
    buzz();
    await refresh();
    router.refresh();
  }

  const publicRules = rules.filter(
    (r) => !r.is_private && !isChallengeRule(r.activity_key) && !HIDDEN_FROM_GRID.includes(r.activity_key) && (!r.adults_only || props.isAdult),
  );
  const resultRules = RESULT_KEYS.map((k) => rules.find((r) => r.activity_key === k)).filter((r): r is EventRule => Boolean(r));
  const chegarId = rules.find((r) => r.activity_key === "chegar")?.id;
  const openApproaches = activities.filter(
    (a) =>
      a.user_id === me &&
      a.rule_id === chegarId &&
      !["cancelled", "rejected"].includes(a.status) &&
      !activities.some((x) => x.approach_id === a.id && !["cancelled", "rejected"].includes(x.status)),
  );
  const privateRules = rules.filter((r) => r.is_private && r.activity_key !== "passar_mal" && (!r.adults_only || props.isAdult));
  const myActivities = activities.filter((a) => a.user_id === me);
  // pendentes que eu posso responder: de outras pessoas, ou denúncias contra mim (só para negar); nunca as que eu denunciei
  const toConfirm = activities.filter(
    (a) => a.status === "pending" && !voted.has(a.id) && a.reported_by !== me && (a.user_id !== me || Boolean(a.reported_by)),
  );
  const live = active ? liveSurprise(surprises, now) : null;
  const doubledRuleId = live?.kind === "double" ? live.rule_id : null;
  const lastWon = surprises.find((x) => x.status === "won" && x.winner_id);
  const activityPoints = (a: Activity) => {
    const r = ruleById.get(a.rule_id);
    return r ? Number(r.base_points) * Number(event.score_multiplier) * Number(a.bonus_multiplier ?? 1) : 0;
  };
  const feed = activities.filter((a) => !a.is_private && a.status !== "cancelled").slice(0, 30);

  return (
    <main className="pb-6">
      {confirmUi}
      {/* ---------- topo ---------- */}
      <header className="sticky top-0 z-30 border-b border-white/5 bg-bg/85 px-4 pb-3 pt-2 backdrop-blur-lg">
        <div className="flex items-center gap-2">
          <Link href="/inicio" aria-label="Voltar" className="-ml-2 flex size-10 items-center justify-center rounded-full text-muted">
            <ChevronLeft />
          </Link>
          <div className="min-w-0 flex-1">
            <h1 className="truncate text-lg font-bold">{event.name}</h1>
            <p className="truncate text-xs text-muted">
              {eventTypeLabel(event.event_type)} · {groupName}
            </p>
          </div>
          {active ? (
            <span className="flex items-center gap-1.5 rounded-full bg-plus/10 px-2.5 py-1 text-xs font-semibold text-plus">
              <span className="size-1.5 animate-pulse rounded-full bg-plus" /> AO VIVO
            </span>
          ) : (
            <span className="rounded-full bg-card px-2.5 py-1 text-xs text-muted">Encerrada</span>
          )}
        </div>
        <div className="mt-3 grid grid-cols-4 gap-2 text-center">
          <Mini icon={<Clock className="size-3.5" />} label="Duração" value={durationLabel(event.starts_at, event.ended_at ?? (active ? null : event.ends_at), now)} />
          <Mini icon={<Users className="size-3.5" />} label="Galera" value={String(participants.length)} />
          <Mini label="Seus pontos" value={myRow ? fmtPoints(Number(myRow.points)) : "—"} accent />
          <Mini label="Posição" value={myRow ? `${myRow.rank_position}º` : "—"} />
        </div>
      </header>

      {active ? (
        <div className="mx-4 mt-3 rounded-2xl bg-card px-4 py-3 text-sm">
          {editEnd === null ? (
            <div className="flex items-center gap-2">
              <Clock className="size-4 text-pink" />
              <span className="flex-1 text-muted">
                {event.ends_at ? (
                  <>
                    Acaba às <span className="font-semibold text-text">{clockLabel(event.ends_at)}</span>
                    {remainingLabel(event.ends_at, now) ? ` · ${remainingLabel(event.ends_at, now)}` : ""}
                  </>
                ) : (
                  "Sem horário de término"
                )}
              </span>
              {canManage ? (
                <button
                  type="button"
                  className="font-semibold text-pink"
                  onClick={() => {
                    setEndError("");
                    setEditEnd(event.ends_at ? toLocalInput(new Date(event.ends_at)) : toLocalInput(new Date(Date.now() + 3 * 3600000)));
                  }}
                >
                  {event.ends_at ? "Mudar" : "Definir"}
                </button>
              ) : null}
            </div>
          ) : (
            <div className="flex flex-col gap-2">
              <label className="text-muted" htmlFor="ends-at">
                Novo horário de término
              </label>
              <input
                id="ends-at"
                type="datetime-local"
                value={editEnd}
                onChange={(e) => setEditEnd(e.target.value)}
                className="min-h-[44px] rounded-xl border border-line bg-bg-2 px-3 text-base outline-none focus:border-pink"
              />
              {endError ? <p className="text-xs text-minus">{endError}</p> : null}
              <div className="flex gap-2">
                <Button className="flex-1" onClick={saveEnd}>
                  Salvar
                </Button>
                <Button variant="ghost" className="flex-1" onClick={() => setEditEnd(null)}>
                  Cancelar
                </Button>
              </div>
            </div>
          )}
        </div>
      ) : null}

      {pendingOffline ? (
        <div className="mx-4 mt-3 flex items-center gap-2 rounded-2xl bg-card px-4 py-3 text-sm text-muted">
          <CloudOff className="size-4" /> {pendingOffline} registro(s) esperando internet para enviar
        </div>
      ) : null}

      {!active ? <EndedBanner ranking={ranking} me={me} /> : null}

      {active && !isParticipant ? (
        <div className="mx-4 mt-4 rounded-[var(--radius-card)] border border-pink/30 bg-pink/5 p-4 text-center">
          <p className="mb-3">Você está no grupo, mas ainda não entrou nesta farra.</p>
          <Button onClick={join} className="w-full">
            Entrar na farra
          </Button>
        </div>
      ) : null}

      {live && isParticipant ? (
        <SurpriseCard
          key={live.id}
          surprise={live}
          rule={live.rule_id ? ruleById.get(live.rule_id) : undefined}
          multiplier={Number(event.score_multiplier)}
          iClaimed={activities.some((a) => a.surprise_id === live.id && a.user_id === me && a.status === "pending")}
          busy={claiming}
          onClaim={() => claim(live)}
          onLog={log}
        />
      ) : null}
      {!live && active && lastWon ? (
        <p className="mx-4 mt-3 flex items-center gap-2 rounded-2xl bg-card px-4 py-3 text-sm">
          <Trophy className="size-4 shrink-0 text-gold" />
          <span className="min-w-0">
            <span className="font-semibold">{personById.get(lastWon.winner_id!)?.first_name || "Alguém"}</span> completou o desafio: {lastWon.title}
          </span>
        </p>
      ) : null}

      {/* ---------- botões de registro ---------- */}
      {active && isParticipant ? (
        <>
          <section className="mt-4 grid grid-cols-2 gap-2.5 px-4">
            {publicRules.map((r) => {
              const doubled = r.id === doubledRuleId;
              const pts = Number(r.base_points) * Number(event.score_multiplier) * (doubled ? 2 : 1);
              return (
                <button
                  key={r.id}
                  type="button"
                  onClick={() => log(r)}
                  className={`flex min-h-24 flex-col justify-between rounded-[var(--radius-card)] border p-4 text-left transition active:scale-95 active:bg-pink/10 ${
                    doubled ? "border-pink bg-pink/15 ring-2 ring-pink/40" : "border-white/5 bg-card"
                  }`}
                >
                  <span className="flex items-start justify-between gap-2 text-[15px] font-semibold leading-tight">
                    {r.label}
                    {doubled ? (
                      <span className="flex shrink-0 items-center gap-0.5 rounded-full bg-pink px-1.5 py-0.5 text-[11px] font-bold text-white">
                        <Zap className="size-3" />
                        2x
                      </span>
                    ) : null}
                  </span>
                  <span className="mt-2 flex items-center justify-between text-sm">
                    <span className={`font-bold tabular-nums ${pts > 0 ? "text-plus" : pts < 0 ? "text-minus" : "text-muted"}`}>{pts ? fmtPoints(pts, true) : "0"}</span>
                    {r.requires_confirmation || doubled ? <span className="text-[11px] text-muted">com confirmação</span> : null}
                  </span>
                </button>
              );
            })}
            {openApproaches.length && resultRules.length ? (
              <div className="col-span-2 rounded-[var(--radius-card)] border border-plus/30 bg-plus/5 p-4">
                <p className="text-sm">
                  Você chegou em alguém às <span className="font-semibold">{new Date(openApproaches[0].created_at).toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit", timeZone: "America/Sao_Paulo" })}</span>. Como foi?
                  {openApproaches.length > 1 ? <span className="text-muted"> ({openApproaches.length} chegadas sem resultado)</span> : null}
                </p>
                <div className="mt-3 grid grid-cols-3 gap-2">
                  {resultRules.map((r) => {
                    const doubled = r.id === doubledRuleId;
                    const pts = Number(r.base_points) * Number(event.score_multiplier) * (doubled ? 2 : 1);
                    return (
                      <button
                        key={r.id}
                        type="button"
                        onClick={() => log(r)}
                        className={`flex flex-col items-center rounded-2xl px-2 py-3 text-center text-sm font-semibold transition active:scale-95 ${doubled ? "bg-pink/20 ring-2 ring-pink/40" : "bg-card"}`}
                      >
                        <span className="leading-tight">{RESULT_LABEL[r.activity_key] ?? r.label}</span>
                        <span className={`mt-1 text-xs tabular-nums ${pts > 0 ? "text-plus" : "text-minus"}`}>
                          {fmtPoints(pts, true)}
                          {doubled ? " 2x" : ""}
                        </span>
                      </button>
                    );
                  })}
                </div>
              </div>
            ) : null}
            <button
              type="button"
              onClick={() => setCustomOpen(true)}
              className="flex min-h-24 flex-col items-center justify-center gap-1 rounded-[var(--radius-card)] border border-dashed border-line p-4 text-sm text-muted transition active:scale-95"
            >
              <Plus className="size-5" /> Atividade personalizada
            </button>
          </section>

          <section className="mx-4 mt-5 rounded-[var(--radius-card)] bg-bg-2 p-4">
            {privateRules.length ? (
              <>
                <h2 className="mb-1 flex items-center gap-2 text-sm font-semibold">
                  <Lock className="size-4 text-muted" /> Só pra você
                </h2>
                <p className="mb-3 text-xs text-muted">Ninguém mais vê.</p>
                <div className="mb-3 flex flex-wrap gap-2">
                  {privateRules.map((r) => (
                    <button key={r.id} type="button" onClick={() => log(r)} className="rounded-full border border-line px-4 py-2.5 text-sm transition active:scale-95">
                      {r.label}
                      <span className="ml-1.5 text-muted">{myActivities.filter((a) => a.rule_id === r.id && a.status !== "cancelled").length || ""}</span>
                    </button>
                  ))}
                </div>
              </>
            ) : null}
            {props.isAdult ? <p className="mb-3 text-xs text-muted">Bebeu? Água entre uma e outra. Ninguém ganha a noite passando mal.</p> : null}
            <button
              type="button"
              onClick={() => setReportOpen(true)}
              className="mb-2 flex w-full items-center justify-center gap-2 rounded-full border border-line px-4 py-3 text-sm"
            >
              <Flag className="size-4" /> Denúncia: ficou de casal ou revogar ponto
            </button>
            <button
              type="button"
              onClick={() => setHelpOpen(true)}
              className="flex w-full items-center justify-center gap-2 rounded-full border border-pink/30 px-4 py-3 text-sm text-pink"
            >
              <HeartHandshake className="size-4" /> Não estou bem, chamar um amigo
            </button>
          </section>
        </>
      ) : null}

      {isParticipant ? (
        <ConfirmList
          items={toConfirm}
          ruleById={ruleById}
          surpriseById={new Map(surprises.map((x) => [x.id, x]))}
          personById={personById}
          me={me}
          onDone={(msg, ok, id) => {
            if (id) setVoted((v) => new Set(v).add(id));
            showToast({ text: msg, tone: ok ? "plus" : "error" });
            refresh();
          }}
        />
      ) : null}

      {/* ---------- ranking ao vivo ---------- */}
      <section className="mt-7 px-4">
        <h2 className="mb-3 flex items-center gap-2 text-lg font-bold">
          Ranking da noite {active ? <span className="size-2 animate-pulse rounded-full bg-plus" /> : null}
        </h2>
        <ol ref={rankRef} className="flex flex-col gap-1.5">
          {ranking.map((r) => {
            const pos = Number(r.rank_position);
            const color = PODIUM[pos - 1];
            const n = nameOf(r);
            return (
              <li key={r.user_id} className={`flex items-center gap-3 rounded-2xl px-3 py-2.5 ${r.user_id === me ? "bg-pink/10 ring-1 ring-pink/30" : "bg-card"}`}>
                <span className="w-6 text-center font-bold tabular-nums" style={{ color: color ?? "#A3A3A3" }}>
                  {pos}
                </span>
                <span className="relative">
                  <Avatar path={r.avatar_path} name={n} size={pos === 1 ? 44 : 36} ring={color} />
                  {pos === 1 && Number(r.points) > 0 ? <Crown className="absolute -top-3 left-1/2 size-4 -translate-x-1/2 text-gold" fill="#FFD700" /> : null}
                </span>
                <span className="min-w-0 flex-1 truncate font-medium">{n}</span>
                <span className="font-bold tabular-nums">{fmtPoints(Number(r.points))}</span>
              </li>
            );
          })}
        </ol>
        {leader && Number(leader.points) > 0 && leader.user_id === me && active ? <p className="mt-2 text-center text-sm text-gold">Você está liderando a noite 👑</p> : null}
      </section>

      <Gallery
        eventId={event.id}
        me={me}
        canUpload={isParticipant}
        canModerate={canManage}
        personById={personById}
        onToast={(text, error) => showToast({ text, tone: error ? "error" : "neutral" })}
      />

      {/* ---------- minha noite ---------- */}
      {myActivities.length ? (
        <section className="mt-7 px-4">
          <h2 className="mb-3 text-lg font-bold">Sua noite</h2>
          <ul className="flex flex-col divide-y divide-line rounded-[var(--radius-card)] bg-card">
            {myActivities.slice(0, 40).map((a) => {
              const r = ruleById.get(a.rule_id);
              const pts = activityPoints(a);
              const undoable = active && !a.reported_by && !["cancelled", "rejected"].includes(a.status);
              return (
                <li key={a.id} className={`flex items-center gap-3 px-4 py-3 ${a.status === "cancelled" || a.status === "rejected" ? "opacity-45" : ""}`}>
                  <time className="w-11 text-xs tabular-nums text-muted">{new Date(a.created_at).toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit", timeZone: "America/Sao_Paulo" })}</time>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-sm font-medium">
                      {r?.label ?? "Atividade"}
                      {Number(a.bonus_multiplier ?? 1) > 1 ? <span className="ml-1 text-pink">2x</span> : null}
                    </span>
                    {a.status !== "valid" ? <span className="block text-xs text-muted">{ACTIVITY_STATUS_LABEL[a.status]}</span> : null}
                  </span>
                  {pts ? <span className={`text-sm font-semibold tabular-nums ${pts > 0 ? "text-plus" : "text-minus"}`}>{fmtPoints(pts, true)}</span> : null}
                  {undoable ? (
                    <button type="button" onClick={() => undo(a.id)} aria-label="Desfazer" className="flex size-8 items-center justify-center rounded-full text-muted hover:text-text">
                      <Undo2 className="size-4" />
                    </button>
                  ) : null}
                </li>
              );
            })}
          </ul>
        </section>
      ) : null}

      {/* ---------- linha do tempo da galera ---------- */}
      {feed.length ? (
        <section className="mt-7 px-4">
          <h2 className="mb-3 text-lg font-bold">Linha do tempo</h2>
          <ul className="flex flex-col gap-2">
            {feed.map((a) => {
              const p = personById.get(a.user_id);
              const r = ruleById.get(a.rule_id);
              return (
                <li key={a.id} className="flex items-center gap-3 text-sm">
                  <Avatar path={p?.avatar_path} name={nameOf(p)} size={28} />
                  <span className="min-w-0 flex-1 truncate">
                    <span className="font-semibold">{p?.first_name || p?.username || "Alguém"}</span> <span className="text-muted">· {r?.label}</span>
                    {a.status === "pending" ? <span className="text-muted"> (aguardando)</span> : null}
                  </span>
                  <time className="text-xs text-muted">{new Date(a.created_at).toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit", timeZone: "America/Sao_Paulo" })}</time>
                </li>
              );
            })}
          </ul>
        </section>
      ) : null}

      {active && canManage ? (
        <div className="mt-10 px-4">
          <Button variant="danger" className="w-full" onClick={endFarra}>
            Encerrar farra
          </Button>
        </div>
      ) : null}

      {helpOpen ? (
        <HelpSheet
          eventId={event.id}
          friends={participants.filter((p) => p.id !== me)}
          onClose={() => setHelpOpen(false)}
          onSent={(n) => {
            setHelpOpen(false);
            showToast({ text: `${n} foi avisado(a). Fica num lugar seguro.`, tone: "neutral" });
          }}
        />
      ) : null}
      {reportOpen ? (
        <ReportSheet
          eventId={event.id}
          people={participants.filter((p) => p.id !== me)}
          activities={activities}
          ruleById={ruleById}
          multiplier={Number(event.score_multiplier)}
          onClose={() => setReportOpen(false)}
          onSent={(msg) => {
            setReportOpen(false);
            showToast({ text: msg, tone: "neutral" });
            refresh();
          }}
        />
      ) : null}
      {customOpen ? (
        <CustomActivity
          eventId={event.id}
          multiplier={Number(event.score_multiplier)}
          existing={rules.map((r) => r.activity_key)}
          onClose={() => setCustomOpen(false)}
          onCreated={() => {
            setCustomOpen(false);
            refresh();
            showToast({ text: "Atividade criada. Ela precisa de confirmação de um amigo para pontuar.", tone: "neutral" });
          }}
        />
      ) : null}

      {toast ? (
        <div className="fixed inset-x-0 bottom-28 z-50 flex justify-center px-4" role="status" aria-live="polite">
          <div
            className={`glass flex max-w-md items-center gap-3 rounded-full border px-5 py-3 text-sm shadow-2xl animate-rise ${
              toast.tone === "plus" ? "border-plus/40" : toast.tone === "minus" || toast.tone === "error" ? "border-minus/40" : "border-white/10"
            }`}
          >
            <span className={toast.tone === "plus" ? "font-semibold text-plus" : toast.tone === "minus" ? "font-semibold text-minus" : toast.tone === "error" ? "text-minus" : ""}>
              {toast.text}
            </span>
            {toast.undoId && active ? (
              <button
                type="button"
                className="font-semibold text-pink"
                onClick={() => {
                  const id = toast.undoId!;
                  setToast(null);
                  undo(id);
                }}
              >
                Desfazer
              </button>
            ) : null}
          </div>
        </div>
      ) : null}
    </main>
  );
}

function Mini({ label, value, icon, accent }: { label: string; value: string; icon?: React.ReactNode; accent?: boolean }) {
  return (
    <div className="rounded-xl bg-card px-1 py-2">
      <p className="flex items-center justify-center gap-1 text-[15px] font-bold tabular-nums" style={accent ? { color: "var(--accent)" } : undefined}>
        {icon}
        {value}
      </p>
      <p className="text-[10px] text-muted">{label}</p>
    </div>
  );
}

function EndedBanner({ ranking, me }: { ranking: RankingRow[]; me: string }) {
  const top = ranking.filter((r) => Number(r.rank_position) <= 3).slice(0, 3);
  const order = [top[1], top[0], top[2]].filter(Boolean);
  const mine = ranking.find((r) => r.user_id === me);
  return (
    <section className="mx-4 mt-4 rounded-[var(--radius-card)] bg-card p-5 text-center">
      <p className="text-sm uppercase tracking-widest text-muted">Fim de noite</p>
      <div className="mt-5 flex items-end justify-center gap-4">
        {order.map((r) => {
          const pos = Number(r.rank_position);
          const n = nameOf(r);
          return (
            <div key={r.user_id} className="flex w-24 flex-col items-center">
              {pos === 1 ? <Crown className="mb-1 size-6 text-gold" fill="#FFD700" /> : null}
              <Avatar path={r.avatar_path} name={n} size={pos === 1 ? 72 : 56} ring={PODIUM[pos - 1]} />
              <p className="mt-2 w-full truncate text-sm font-semibold">{r.first_name || r.username}</p>
              <p className="text-xs tabular-nums text-muted">{fmtPoints(Number(r.points))}</p>
              <div className="mt-2 w-full rounded-t-xl" style={{ height: pos === 1 ? 56 : pos === 2 ? 40 : 28, background: `${PODIUM[pos - 1]}33` }} />
            </div>
          );
        })}
      </div>
      {mine ? (
        <p className="mt-4 text-sm text-muted">
          Você terminou em <span className="font-semibold text-text">{mine.rank_position}º</span> com {fmtPoints(Number(mine.points))} pontos.
        </p>
      ) : null}
      <p className="mt-2 text-xs text-muted">A retrospectiva completa e o card para Stories chegam numa próxima etapa.</p>
    </section>
  );
}
