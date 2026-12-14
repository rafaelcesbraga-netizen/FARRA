"use client";

import { EmptyState } from "@/components/ui/EmptyState";
import { notificationHref, notificationText, timeAgo } from "@/lib/notifications";
import { createClient } from "@/lib/supabase/client";
import type { Notification } from "@/lib/types";
import { Bell } from "lucide-react";
import Link from "next/link";
import { useEffect, useState } from "react";

export function NotificationList({ userId, initial }: { userId: string; initial: Notification[] }) {
  const [items, setItems] = useState(initial);

  useEffect(() => {
    const supabase = createClient();
    // marca como lidas ao abrir
    if (initial.some((n) => !n.read_at)) {
      supabase.from("notifications").update({ read_at: new Date().toISOString() }).eq("user_id", userId).is("read_at", null).then(() => {});
    }
    // novas notificações em tempo real
    const channel = supabase
      .channel(`notifications:${userId}`)
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "notifications", filter: `user_id=eq.${userId}` }, (payload) =>
        setItems((s) => [payload.new as Notification, ...s]),
      )
      .subscribe();
    return () => {
      supabase.removeChannel(channel);
    };
  }, [userId, initial]);

  if (!items.length) {
    return (
      <div className="px-4 pt-4">
        <EmptyState icon={<Bell />} title="Tudo quieto por aqui">
          Convites, confirmações e mudanças no ranking aparecem aqui.
        </EmptyState>
      </div>
    );
  }
  return (
    <ul className="flex flex-col px-4">
      {items.map((n) => (
        <li key={n.id} className="flex items-start gap-3 border-b border-line py-4">
          <span className={`mt-1.5 size-2 shrink-0 rounded-full ${n.read_at ? "bg-transparent" : "bg-pink"}`} />
          {notificationHref(n) ? (
            <Link href={notificationHref(n)!} className="flex-1 text-[15px] hover:text-pink">
              {notificationText(n)}
            </Link>
          ) : (
            <p className="flex-1 text-[15px]">{notificationText(n)}</p>
          )}
          <time className="shrink-0 text-xs text-muted" dateTime={n.created_at}>
            {timeAgo(n.created_at)}
          </time>
        </li>
      ))}
    </ul>
  );
}
