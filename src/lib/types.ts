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
