"use client";

import { fmtPoints } from "@/lib/events";
import { mmss, secondsLeft } from "@/lib/surprises";
import type { EventRule, Surprise } from "@/lib/types";
import { Hourglass, Pause, Sparkles, Zap } from "lucide-react";
import { useEffect, useState } from "react";

/** Card do desafio surpresa ou do ponto em dobro que está no ar. */
export function SurpriseCard({
  surprise,
  rule,
  multiplier,
  iClaimed,
  busy,
  onClaim,
  onLog,
}: {
  surprise: Surprise;
  rule: EventRule | undefined;
  multiplier: number;
  iClaimed: boolean;
  busy: boolean;
  onClaim: () => void;
  onLog: (rule: EventRule) => void;
}) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    if (surprise.status !== "active") return;
    const t = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(t);
  }, [surprise.status]);

  const left = secondsLeft(surprise, now);
  const paused = surprise.status === "paused";
  const base = rule ? Number(rule.base_points) * multiplier : 0;
  const isChallenge = surprise.kind === "challenge";
  const pts = isChallenge ? base : base * 2;
  const pct = Math.min(100, (left / surprise.duration_s) * 100);

  return (
    <section
      className={`mx-4 mt-4 overflow-hidden rounded-[var(--radius-card)] border p-4 ${
        isChallenge ? "border-gold/40 bg-gold/10" : "border-pink/40 bg-pink/10"
      }`}
      aria-live="polite"
    >
      <div className="flex items-center gap-2 text-xs font-bold uppercase tracking-widest">
        {isChallenge ? <Sparkles className="size-4 text-gold" /> : <Zap className="size-4 text-pink" />}
        <span className={isChallenge ? "text-gold" : "text-pink"}>{isChallenge ? "Desafio surpresa" : "Ponto em dobro"}</span>
        <span className="ml-auto flex items-center gap-1 tabular-nums text-text">
          {paused ? <Pause className="size-3.5" /> : <Hourglass className="size-3.5" />}
          {mmss(left)}
        </span>
      </div>

      <p className="mt-2 text-lg font-bold leading-snug">
        {isChallenge ? surprise.title : `${surprise.title} vale o dobro`}
      </p>
      <p className="mt-0.5 text-sm text-muted">
        {pts ? <span className="font-semibold text-plus">{fmtPoints(pts, true)}</span> : null}
        {isChallenge ? (surprise.everyone ? " para todo mundo da farra" : " para quem completar primeiro") : " cada vez, com confirmação de um amigo"}
      </p>

      <div className="mt-3 h-1.5 overflow-hidden rounded-full bg-white/10">
        <div className={`h-full rounded-full ${isChallenge ? "bg-gold" : "bg-pink"}`} style={{ width: `${pct}%` }} />
      </div>

      {paused ? (
        <p className="mt-3 text-sm">
          ⏸️ Tempo pausado: alguém disse que cumpriu e está esperando confirmação. Se 2 negarem, o tempo volta a correr.
        </p>
      ) : null}

      {isChallenge ? (
        <button
          type="button"
          disabled={iClaimed || busy}
          onClick={onClaim}
          className="mt-3 w-full rounded-full bg-gold py-3 text-sm font-bold text-black transition active:scale-95 disabled:opacity-50"
        >
          {iClaimed ? "Você marcou. Esperando um amigo confirmar" : "Cumpri o desafio!"}
        </button>
      ) : rule ? (
        <button
          type="button"
          disabled={busy}
          onClick={() => onLog(rule)}
          className="mt-3 w-full rounded-full bg-pink py-3 text-sm font-bold text-white transition active:scale-95 disabled:opacity-50"
        >
          Registrar {rule.label} em dobro
        </button>
      ) : null}
    </section>
  );
}
