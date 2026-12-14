"use client";

import { useCallback, useRef, useState } from "react";
import { Button } from "./Button";
import { Sheet } from "./Sheet";

type Ask = { title: string; text?: string; confirmLabel?: string; danger?: boolean };

/**
 * Troca o confirm() do navegador por um painel no estilo do app.
 * Uso: const [confirm, confirmUi] = useConfirm(); if (await confirm({...})) ...; e renderize {confirmUi}.
 */
export function useConfirm(z = "z-[70]") {
  const [ask, setAsk] = useState<Ask | null>(null);
  const resolver = useRef<((ok: boolean) => void) | null>(null);

  const confirm = useCallback(
    (a: Ask) =>
      new Promise<boolean>((resolve) => {
        resolver.current = resolve;
        setAsk(a);
      }),
    [],
  );

  const answer = useCallback((ok: boolean) => {
    resolver.current?.(ok);
    resolver.current = null;
    setAsk(null);
  }, []);
  const cancel = useCallback(() => answer(false), [answer]);

  const ui = ask ? (
    <Sheet title={ask.title} onClose={cancel} z={z}>
      {ask.text ? <p className="text-[15px] leading-relaxed text-muted">{ask.text}</p> : null}
      <div className="mt-6 flex flex-col gap-2">
        <Button variant={ask.danger ? "danger" : "primary"} onClick={() => answer(true)}>
          {ask.confirmLabel ?? "Confirmar"}
        </Button>
        <Button variant="ghost" onClick={cancel}>
          Cancelar
        </Button>
      </div>
    </Sheet>
  ) : null;

  return [confirm, ui] as const;
}
