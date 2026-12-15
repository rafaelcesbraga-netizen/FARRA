"use client";

import { createClient } from "@/lib/supabase/client";
import { pushSupport, urlBase64ToUint8Array, VAPID_PUBLIC_KEY, type PushSupport } from "@/lib/push";
import { useCallback, useEffect, useMemo, useState } from "react";

type State = { support: PushSupport | "checking"; on: boolean; denied: boolean };

function detect(): PushSupport {
  const standalone =
    window.matchMedia("(display-mode: standalone)").matches || (navigator as Navigator & { standalone?: boolean }).standalone === true;
  return pushSupport({ ua: navigator.userAgent, standalone, hasPush: "PushManager" in window, hasSW: "serviceWorker" in navigator });
}

async function currentSubscription() {
  const reg = await navigator.serviceWorker.register("/sw.js", { scope: "/" });
  await navigator.serviceWorker.ready;
  return { reg, sub: await reg.pushManager.getSubscription() };
}

/** Liga/desliga as notificações no celular deste aparelho. */
export function usePush(userId: string) {
  const supabase = useMemo(() => createClient(), []);
  const [state, setState] = useState<State>({ support: "checking", on: false, denied: false });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  const save = useCallback(
    async (sub: PushSubscription) => {
      const j = sub.toJSON() as { endpoint: string; keys: { p256dh: string; auth: string } };
      const { error } = await supabase
        .from("push_subscriptions")
        .insert({ user_id: userId, endpoint: j.endpoint, p256dh: j.keys.p256dh, auth: j.keys.auth, user_agent: navigator.userAgent.slice(0, 200) });
      if (error && error.code !== "23505") throw error; // 23505 = já cadastrado
    },
    [supabase, userId],
  );

  useEffect(() => {
    const support = detect();
    if (support !== "ok") {
      Promise.resolve().then(() => setState({ support, on: false, denied: false }));
      return;
    }
    currentSubscription()
      .then(async ({ sub }) => {
        if (sub) await save(sub).catch(() => undefined); // garante que o banco conhece este aparelho
        setState({ support, on: Boolean(sub) && Notification.permission === "granted", denied: Notification.permission === "denied" });
      })
      .catch(() => setState({ support: "unsupported", on: false, denied: false }));
  }, [save]);

  const enable = useCallback(async () => {
    setBusy(true);
    setError("");
    try {
      const permission = await Notification.requestPermission(); // precisa vir de um toque
      if (permission !== "granted") {
        setState((s) => ({ ...s, denied: permission === "denied" }));
        return;
      }
      const { reg, sub: existing } = await currentSubscription();
      const sub =
        existing ?? (await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: urlBase64ToUint8Array(VAPID_PUBLIC_KEY) }));
      await save(sub);
      setState((s) => ({ ...s, on: true, denied: false }));
    } catch {
      setError("Não deu para ativar agora. Tente de novo.");
    } finally {
      setBusy(false);
    }
  }, [save]);

  const disable = useCallback(async () => {
    setBusy(true);
    try {
      const { sub } = await currentSubscription();
      if (sub) {
        await supabase.from("push_subscriptions").delete().eq("endpoint", sub.endpoint);
        await sub.unsubscribe();
      }
      setState((s) => ({ ...s, on: false }));
    } finally {
      setBusy(false);
    }
  }, [supabase]);

  return { ...state, busy, error, enable, disable };
}
