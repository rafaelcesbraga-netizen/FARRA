"use client";

import { Button } from "@/components/ui/Button";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import { useRouter } from "next/navigation";
import { useState } from "react";

export function JoinButton({ code }: { code: string }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  return (
    <div className="mt-8 w-full max-w-xs">
      <Button
        className="w-full"
        loading={busy}
        onClick={async () => {
          setBusy(true);
          setError("");
          const { data, error } = await createClient().rpc("join_group_with_code", { p_code: code });
          if (error) {
            setBusy(false);
            return setError(friendlyError(error));
          }
          router.replace(`/grupos/${data}`);
          router.refresh();
        }}
      >
        Entrar no grupo
      </Button>
      {error ? <p className="mt-3 text-sm text-minus">{error}</p> : null}
    </div>
  );
}
