import { getMe } from "@/lib/data";
import { passedEndTime } from "@/lib/events";
import { isAdminRole } from "@/lib/groups";
import type { Activity, EventRule, FarraEvent, MemberRole, MiniProfile, RankingRow } from "@/lib/types";
import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { FarraLive } from "./FarraLive";

export const metadata: Metadata = { title: "Farra" };

export default async function FarraPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const { supabase, userId, profile } = await getMe();

  let { data: event } = await supabase.from("events").select("*").eq("id", id).maybeSingle<FarraEvent>();
  if (!event) notFound();
  // passou do horário de término: encerra agora (caso o relógio do banco ainda não tenha rodado)
  if (passedEndTime(event)) {
    await supabase.rpc("close_expired_events");
    ({ data: event } = await supabase.from("events").select("*").eq("id", id).maybeSingle<FarraEvent>());
    if (!event) notFound();
  }

  const [{ data: group }, { data: me }, { data: rules }, { data: parts }, { data: acts }, { data: ranking }, { data: prefs }] = await Promise.all([
    supabase.from("groups").select("id, name").eq("id", event.group_id).single<{ id: string; name: string }>(),
    supabase.from("group_members").select("role").eq("group_id", event.group_id).eq("user_id", userId).maybeSingle<{ role: MemberRole }>(),
    supabase.from("event_rules").select("*").eq("event_id", id).order("sort_order"),
    supabase.from("event_participants").select("user_id, profile:profiles(id, username, first_name, last_name, avatar_path)").eq("event_id", id),
    supabase.from("activities").select("*").eq("event_id", id).order("created_at", { ascending: false }).limit(200),
    supabase.rpc("event_ranking", { p_event_id: id }),
    supabase.from("user_preferences").select("haptics, reduce_motion").eq("user_id", userId).maybeSingle<{ haptics: boolean; reduce_motion: boolean }>(),
  ]);

  const participants = ((parts ?? []) as unknown as { user_id: string; profile: MiniProfile | null }[])
    .map((p) => p.profile)
    .filter((p): p is MiniProfile => Boolean(p));

  return (
    <FarraLive
      event={event}
      groupName={group?.name ?? ""}
      me={userId}
      isAdult={Boolean(profile.birth_date)}
      canManage={event.created_by === userId || isAdminRole(me?.role)}
      initialRules={(rules ?? []) as EventRule[]}
      initialParticipants={participants}
      initialActivities={(acts ?? []) as Activity[]}
      initialRanking={(ranking ?? []) as RankingRow[]}
      haptics={prefs?.haptics ?? true}
      reduceMotion={prefs?.reduce_motion ?? false}
    />
  );
}
