"use client";

import { Avatar } from "@/components/ui/Avatar";
import { Button } from "@/components/ui/Button";
import { friendlyError } from "@/lib/errors";
import { daysFromNow, expiresLabel, inviteUrl } from "@/lib/groups";
import { createClient } from "@/lib/supabase/client";
import type { GroupInvite } from "@/lib/types";
import { Check, Copy, QrCode, Search, Share2, X } from "lucide-react";
import QRCode from "qrcode";
import { useEffect, useState } from "react";

type Found = { id: string; username: string; first_name: string; last_name: string; avatar_path: string | null };

const DURATIONS = [
  { days: 1, label: "1 dia" },
  { days: 7, label: "7 dias" },
  { days: 30, label: "30 dias" },
];

export function InvitePanel({ groupId, groupName, origin, initial }: { groupId: string; groupName: string; origin: string; initial: GroupInvite[] }) {
  const [invites, setInvites] = useState(initial.filter((i) => !i.invited_user_id));
  const [days, setDays] = useState(7);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  async function create() {
    setBusy(true);
    setError("");
    const { data, error } = await createClient()
      .from("group_invites")
      .insert({ group_id: groupId, expires_at: daysFromNow(days) })
      .select("id, code, invited_user_id, expires_at, max_uses, uses, revoked_at, created_at")
      .single<GroupInvite>();
    setBusy(false);
    if (error) return setError(friendlyError(error));
    setInvites((s) => [data, ...s]);
  }

  async function revoke(id: string) {
    const { error } = await createClient().from("group_invites").update({ revoked_at: new Date().toISOString() }).eq("id", id);
    if (error) return setError(friendlyError(error));
    setInvites((s) => s.filter((i) => i.id !== id));
  }

  return (
    <div className="flex flex-col gap-4">
      <div className="rounded-[var(--radius-card)] bg-card p-4">
        <p className="mb-3 text-sm text-muted">Link e código de convite</p>
        <div className="mb-3 flex gap-2" role="radiogroup" aria-label="Validade do convite">
          {DURATIONS.map((d) => (
            <button
              key={d.days}
              type="button"
              role="radio"
              aria-checked={days === d.days}
              onClick={() => setDays(d.days)}
              className={`flex-1 rounded-full border px-3 py-2 text-sm transition ${days === d.days ? "border-pink bg-pink/10 text-pink" : "border-line text-muted"}`}
            >
              {d.label}
            </button>
          ))}
        </div>
        <Button className="w-full" onClick={create} loading={busy}>
          Gerar convite
        </Button>
        {error ? <p className="mt-2 text-sm text-minus">{error}</p> : null}
      </div>

      {invites.map((inv) => (
        <InviteCard key={inv.id} invite={inv} origin={origin} groupName={groupName} onRevoke={() => revoke(inv.id)} />
      ))}

      <UserSearch groupId={groupId} />
    </div>
  );
}

function InviteCard({ invite, origin, groupName, onRevoke }: { invite: GroupInvite; origin: string; groupName: string; onRevoke: () => void }) {
  const url = inviteUrl(origin, invite.code);
  const [qr, setQr] = useState<string | null>(null);
  const [showQr, setShowQr] = useState(false);
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    QRCode.toDataURL(url, { margin: 1, width: 480, color: { dark: "#080808", light: "#FFFFFF" } }).then(setQr, () => setQr(null));
  }, [url]);

  async function copy() {
    try {
      await navigator.clipboard.writeText(url);
      setCopied(true);
      setTimeout(() => setCopied(false), 1800);
    } catch {
      /* navegador sem permissão para copiar: o link continua visível na tela */
    }
  }

  async function share() {
    const text = `Bora pro ${groupName} no FARRA! Código: ${invite.code}`;
    if (navigator.share) {
      try {
        await navigator.share({ title: "Convite FARRA", text, url });
      } catch {
        /* pessoa cancelou */
      }
    } else copy();
  }

  return (
    <div className="rounded-[var(--radius-card)] border border-pink/25 bg-pink/5 p-4">
      <div className="flex items-start justify-between gap-3">
        <div>
          <p className="font-mono text-2xl font-bold tracking-[0.25em] text-pink">{invite.code}</p>
          <p className="mt-1 text-xs text-muted">
            {expiresLabel(invite.expires_at)} · usado {invite.uses} {invite.uses === 1 ? "vez" : "vezes"}
          </p>
        </div>
        <button type="button" onClick={onRevoke} className="flex items-center gap-1 rounded-full px-2 py-1 text-xs text-muted hover:text-minus" aria-label="Revogar convite">
          <X className="size-4" /> Revogar
        </button>
      </div>
      <p className="mt-3 truncate rounded-xl bg-bg-2 px-3 py-2 text-xs text-muted">{url}</p>
      <div className="mt-3 grid grid-cols-3 gap-2">
        <SmallBtn onClick={copy} icon={copied ? <Check className="size-4 text-plus" /> : <Copy className="size-4" />} label={copied ? "Copiado" : "Copiar"} />
        <SmallBtn onClick={share} icon={<Share2 className="size-4" />} label="Enviar" />
        <SmallBtn onClick={() => setShowQr(!showQr)} icon={<QrCode className="size-4" />} label="QR Code" />
      </div>
      {showQr && qr ? (
        <div className="mt-4 flex justify-center">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={qr} alt={`QR Code do convite ${invite.code}`} className="size-56 rounded-2xl bg-white p-2" />
        </div>
      ) : null}
    </div>
  );
}

function SmallBtn({ onClick, icon, label }: { onClick: () => void; icon: React.ReactNode; label: string }) {
  return (
    <button type="button" onClick={onClick} className="flex items-center justify-center gap-1.5 rounded-full border border-line bg-bg-2 py-2 text-sm hover:border-pink/50">
      {icon}
      {label}
    </button>
  );
}

function UserSearch({ groupId }: { groupId: string }) {
  const [q, setQ] = useState("");
  const [results, setResults] = useState<Found[]>([]);
  const [invited, setInvited] = useState<Record<string, boolean>>({});
  const [error, setError] = useState("");
  const term = q.trim().replace(/^@/, "").toLowerCase();

  useEffect(() => {
    if (term.length < 2) return;
    let cancelled = false;
    const t = setTimeout(async () => {
      const { data } = await createClient().rpc("search_profiles", { p_query: term });
      if (!cancelled) setResults((data ?? []) as Found[]);
    }, 300);
    return () => {
      cancelled = true;
      clearTimeout(t);
    };
  }, [term]);

  async function invite(userId: string) {
    setError("");
    const { error } = await createClient()
      .from("group_invites")
      .insert({ group_id: groupId, invited_user_id: userId, max_uses: 1, expires_at: daysFromNow(7) });
    if (error) return setError(friendlyError(error));
    setInvited((s) => ({ ...s, [userId]: true }));
  }

  const shown = term.length >= 2 ? results : [];
  return (
    <div className="rounded-[var(--radius-card)] bg-card p-4">
      <label htmlFor="user-search" className="mb-2 block text-sm text-muted">
        Convidar pelo nome de usuário
      </label>
      <div className="relative">
        <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted" />
        <input
          id="user-search"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          placeholder="Buscar pelo @ do amigo"
          autoCapitalize="none"
          className="h-12 w-full rounded-2xl border border-line bg-bg-2 pl-9 pr-4 outline-none focus:border-pink"
        />
      </div>
      {error ? <p className="mt-2 text-sm text-minus">{error}</p> : null}
      {shown.length ? (
        <ul className="mt-3 flex flex-col gap-1">
          {shown.map((p) => {
            const name = [p.first_name, p.last_name].filter(Boolean).join(" ") || p.username;
            return (
              <li key={p.id} className="flex items-center gap-3 rounded-xl px-1 py-1.5">
                <Avatar path={p.avatar_path} name={name} size={36} />
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-sm font-medium">{name}</span>
                  <span className="block text-xs text-muted">@{p.username}</span>
                </span>
                <button
                  type="button"
                  disabled={invited[p.id]}
                  onClick={() => invite(p.id)}
                  className="rounded-full bg-pink px-3 py-1.5 text-xs font-semibold text-bg disabled:bg-card disabled:text-plus"
                >
                  {invited[p.id] ? "Convidado" : "Convidar"}
                </button>
              </li>
            );
          })}
        </ul>
      ) : term.length >= 2 ? (
        <p className="mt-3 text-sm text-muted">Ninguém encontrado com esse @.</p>
      ) : null}
    </div>
  );
}
