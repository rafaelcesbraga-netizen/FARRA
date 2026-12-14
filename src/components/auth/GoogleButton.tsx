"use client";

import { Button } from "@/components/ui/Button";
import { friendlyError } from "@/lib/errors";
import { createClient } from "@/lib/supabase/client";
import { useState } from "react";

/** Só funciona depois de ativar o Google em Authentication > Providers no Supabase. */
export function GoogleButton({ next = "/inicio" }: { next?: string }) {
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  return (
    <div>
      <Button
        type="button"
        variant="secondary"
        className="w-full"
        loading={loading}
        onClick={async () => {
          setLoading(true);
          setError("");
          const { error } = await createClient().auth.signInWithOAuth({
            provider: "google",
            options: { redirectTo: `${window.location.origin}/auth/confirm?next=${encodeURIComponent(next)}` },
          });
          if (error) {
            setLoading(false);
            setError(
              error.message.toLowerCase().includes("provider is not enabled")
                ? "O login com Google ainda não foi ativado neste FARRA."
                : friendlyError(error),
            );
          }
        }}
      >
        <svg viewBox="0 0 24 24" className="size-5" aria-hidden>
          <path fill="#fff" d="M21.6 12.23c0-.68-.06-1.36-.18-2.02H12v3.83h5.4a4.62 4.62 0 0 1-2 3.03v2.5h3.24c1.9-1.75 2.96-4.33 2.96-7.34Z" />
          <path fill="#a3a3a3" d="M12 22c2.7 0 4.98-.9 6.64-2.43l-3.24-2.5c-.9.6-2.05.95-3.4.95-2.6 0-4.82-1.76-5.6-4.13H3.06v2.58A10 10 0 0 0 12 22Z" />
          <path fill="#737373" d="M6.4 13.89a6 6 0 0 1 0-3.78V7.53H3.06a10 10 0 0 0 0 8.94l3.34-2.58Z" />
          <path fill="#d4d4d4" d="M12 5.98c1.47 0 2.79.5 3.83 1.5l2.87-2.87A9.62 9.62 0 0 0 12 2 10 10 0 0 0 3.06 7.53L6.4 10.1C7.18 7.74 9.4 5.98 12 5.98Z" />
        </svg>
        Continuar com Google
      </Button>
      {error ? <p className="mt-2 text-center text-sm text-muted">{error}</p> : null}
    </div>
  );
}
