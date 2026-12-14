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
