"use client";

import { Button } from "@/components/ui/Button";
import { useConfirm } from "@/components/ui/useConfirm";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import type { MemberRole } from "@/lib/types";
import { MoreVertical } from "lucide-react";
import { useRouter } from "next/navigation";
import { useState } from "react";

export function MemberMenu({ groupId, userId, role, name, iAmOwner }: { groupId: string; userId: string; role: MemberRole; name: string; iAmOwner: boolean }) {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [confirm, confirmUi] = useConfirm();

  async function run(fn: () => PromiseLike<{ error: unknown }>) {
    setBusy(true);
    setError("");
    const { error } = await fn();
    setBusy(false);
    if (error) {
      setOpen(true); // mostra o erro dentro do menu
      return setError(friendlyError(error));
    }
    setOpen(false);
    router.refresh();
  }

  const supabase = createClient();
  return (
    <div className="relative">
      <button type="button" aria-label={`Opções para ${name}`} onClick={() => setOpen(!open)} className="flex size-9 items-center justify-center rounded-full text-muted hover:text-text">
        <MoreVertical className="size-5" />
      </button>
      {confirmUi}
      {open ? <button type="button" aria-label="Fechar menu" className="fixed inset-0 z-10 cursor-default" onClick={() => setOpen(false)} /> : null}
      {open ? (
        <div className="absolute right-0 top-10 z-20 animate-fade flex w-56 flex-col gap-1 rounded-2xl border border-line bg-bg-2 p-2 shadow-2xl">
          <button
            type="button"
            disabled={busy}
            className="rounded-xl px-3 py-2.5 text-left text-sm hover:bg-card"
            onClick={() =>
              run(() =>
                supabase
                  .from("group_members")
                  .update({ role: role === "admin" ? "member" : "admin" })
                  .eq("group_id", groupId)
                  .eq("user_id", userId),
              )
            }
          >
            {role === "admin" ? "Tirar de admin" : "Tornar admin"}
          </button>
          <button
            type="button"
            disabled={busy}
            className="rounded-xl px-3 py-2.5 text-left text-sm text-minus hover:bg-card"
            onClick={async () => {
              setOpen(false);
              if (await confirm({ title: `Remover ${name}?`, text: "A pessoa sai do grupo, mas os pontos das farras passadas continuam no histórico.", confirmLabel: "Remover do grupo", danger: true }))
                run(() => supabase.from("group_members").delete().eq("group_id", groupId).eq("user_id", userId));
            }}
          >
            Remover do grupo
          </button>
          {iAmOwner ? (
            <button
              type="button"
              disabled={busy}
              className="rounded-xl px-3 py-2.5 text-left text-sm hover:bg-card"
              onClick={async () => {
                setOpen(false);
                if (await confirm({ title: "Passar a posse do grupo?", text: `${name} vira dono do grupo e você continua como admin.`, confirmLabel: "Passar a posse" }))
                  run(() => supabase.rpc("transfer_group_ownership", { p_group_id: groupId, p_new_owner: userId }));
              }}
            >
              Passar a posse do grupo
            </button>
          ) : null}
          {error ? <p className="px-3 py-1 text-xs text-minus">{error}</p> : null}
        </div>
      ) : null}
    </div>
  );
}

export function LeaveGroup({ groupId, userId, isOwner }: { groupId: string; userId: string; isOwner: boolean }) {
  const router = useRouter();
  const [confirming, setConfirming] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  if (isOwner) {
    return <p className="text-center text-xs text-muted">Você é o dono deste grupo. Para sair, primeiro passe a posse para outro membro.</p>;
  }
  if (!confirming) {
    return (
      <button type="button" onClick={() => setConfirming(true)} className="w-full text-center text-sm text-muted hover:text-minus">
        Sair do grupo
      </button>
    );
  }
  return (
    <div className="flex flex-col gap-3 rounded-[var(--radius-card)] border border-minus/30 bg-minus/5 p-4">
      <p className="text-sm">Sair do grupo? Seus pontos ficam no histórico, mas você deixa de ver o grupo.</p>
      {error ? <p className="text-sm text-minus">{error}</p> : null}
      <div className="grid grid-cols-2 gap-3">
        <Button variant="secondary" onClick={() => setConfirming(false)}>
          Cancelar
        </Button>
        <Button
          variant="danger"
          loading={busy}
          onClick={async () => {
            setBusy(true);
            const { error } = await createClient().from("group_members").delete().eq("group_id", groupId).eq("user_id", userId);
            setBusy(false);
            if (error) return setError(friendlyError(error));
            router.replace("/grupos");
            router.refresh();
          }}
        >
          Sair
        </Button>
      </div>
    </div>
  );
}
