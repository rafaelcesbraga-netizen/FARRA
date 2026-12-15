export type Profile = {
  id: string;
  username: string;
  first_name: string;
  last_name: string;
  birth_date: string | null;
  bio: string | null;
  avatar_path: string | null;
  cover_path: string | null;
  accent_color: string;
  app_background: string;
  pinned_achievements: string[];
  onboarded: boolean;
  created_at: string;
};

export type HomeStats = {
  total_points: number;
  position_all: number | null;
  position_month: number | null;
  events_count: number;
  weekend_streak: number;
  active_event_id: string | null;
};

export type Notification = {
  id: string;
  type: string;
  payload: Record<string, unknown>;
  read_at: string | null;
  created_at: string;
};

export type Group = {
  id: string;
  name: string;
  description: string | null;
  rules_text: string | null;
  avatar_path: string | null;
  cover_path: string | null;
  privacy: "private" | "invite_only";
  score_multiplier: number;
  created_by: string | null;
  archived_at: string | null;
  created_at: string;
};

export type MemberRole = "owner" | "admin" | "member";

export type GroupMember = {
  user_id: string;
  role: MemberRole;
  joined_at: string;
  profile: { id: string; username: string; first_name: string; last_name: string; avatar_path: string | null } | null;
};

export type GroupInvite = {
  id: string;
  code: string;
  invited_user_id: string | null;
  expires_at: string;
  max_uses: number | null;
  uses: number;
  revoked_at: string | null;
  created_at: string;
};

export type RankingRow = {
  user_id: string;
  username: string;
  first_name: string;
  last_name: string;
  avatar_path: string | null;
  points: number;
  rank_position: number;
  events_count?: number;
};

export type FarraEvent = {
  id: string;
  group_id: string;
  created_by: string | null;
  name: string;
  event_type: string;
  description: string | null;
  location: string | null;
  starts_at: string;
  ended_at: string | null;
  ends_at: string | null;
  status: "active" | "ended";
  score_multiplier: number;
  created_at: string;
};

export type EventRule = {
  id: string;
  activity_key: string;
  label: string;
  base_points: number;
  requires_confirmation: boolean;
  is_private: boolean;
  adults_only: boolean;
  is_custom: boolean;
  sort_order: number;
};

export type Activity = {
  id: string;
  event_id: string;
  user_id: string;
  rule_id: string;
  note: string | null;
  client_id: string;
  status: "valid" | "pending" | "confirmed" | "rejected" | "disputed" | "cancelled";
  is_private: boolean;
  bonus_multiplier?: number;
  surprise_id?: string | null;
  approach_id?: string | null;
  reported_by?: string | null;
  revokes_activity_id?: string | null;
  created_at: string;
};

/** Desafio surpresa ou ponto em dobro de uma farra. */
export type Surprise = {
  id: string;
  event_id: string;
  kind: "challenge" | "double";
  origin: "random" | "quiet";
  challenge_key: string | null;
  title: string;
  rule_id: string | null;
  everyone: boolean;
  duration_s: number;
  started_at: string | null;
  deadline: string | null;
  remaining_s: number | null;
  status: "active" | "paused" | "won" | "expired";
  winner_id: string | null;
};

export type MiniProfile = { id: string; username: string; first_name: string; last_name: string; avatar_path: string | null };

export type Photo = {
  id: string;
  event_id: string;
  uploader_id: string;
  storage_path: string;
  caption: string | null;
  width: number | null;
  height: number | null;
  allow_download: boolean;
  removal_requested_by: string[];
  media_type?: "image" | "video";
  poster_path?: string | null;
  duration_s?: number | null;
  taken_at: string;
  created_at: string;
};
