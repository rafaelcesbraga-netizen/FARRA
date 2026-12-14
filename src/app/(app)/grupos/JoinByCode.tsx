"use client";

import { Button } from "@/components/ui/Button";
import { parseInviteCode } from "@/lib/groups";
import { useRouter } from "next/navigation";
import { useState } from "react";

export function JoinByCode() {
  const router = useRouter();
  const [code, setCode] = useState("");
  const parsed = parseInviteCode(code);
  return (
    <form
      className="rounded-[var(--radius-card)] border border-line p-4"
      onSubmit={(e) => {
        e.preventDefault();
        if (parsed.length >= 4) router.push(`/convite/${parsed}`);
      }}
    >
      <label htmlFor="code" className="mb-2 block text-sm font-medium text-muted">
        Tem um código de convite?
      </label>
      <div className="flex gap-2">
        <input
          id="code"
          value={code}
          onChange={(e) => setCode(e.target.value)}
          placeholder="Ex.: 7F3K9QXA ou cole o link"
          autoCapitalize="characters"
          className="h-12 min-w-0 flex-1 rounded-2xl border border-line bg-bg-2 px-4 uppercase tracking-widest outline-none focus:border-pink"
        />
        <Button type="submit" className="!h-12 !min-h-12 !px-5" disabled={parsed.length < 4}>
          Entrar
        </Button>
      </div>
    </form>
  );
}
