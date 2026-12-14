import { PageHeader } from "@/components/app/PageHeader";
import { getMe } from "@/lib/data";
import type { Notification } from "@/lib/types";
import type { Metadata } from "next";
import { NotificationList } from "./NotificationList";

export const metadata: Metadata = { title: "Notificações" };

export default async function Page() {
  const { supabase, userId } = await getMe();
  const { data } = await supabase
    .from("notifications")
    .select("id,type,payload,read_at,created_at")
    .eq("user_id", userId)
    .order("created_at", { ascending: false })
    .limit(50);
  return (
    <>
      <PageHeader title="Notificações" back="/inicio" />
      <NotificationList userId={userId} initial={(data ?? []) as Notification[]} />
    </>
  );
}
