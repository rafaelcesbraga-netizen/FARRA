-- =====================================================================
-- FARRA — Migração 1: estrutura do banco (tabelas, tipos, índices)
-- Execute no Supabase: SQL Editor > cole o arquivo > Run
-- (ou: supabase db push, se usar a CLI)
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- Tipos ----------
create type public.member_role       as enum ('owner', 'admin', 'member');
create type public.friendship_status as enum ('pending', 'accepted', 'blocked');
create type public.group_privacy     as enum ('private', 'invite_only');
create type public.event_type        as enum ('festa','resenha','balada','aniversario','churrasco','viagem','festival','carnaval','reveillon','outro');
create type public.event_status      as enum ('active', 'ended');
create type public.activity_status   as enum ('valid', 'pending', 'confirmed', 'rejected', 'disputed', 'cancelled');
create type public.confirmation_decision as enum ('confirmed', 'rejected', 'disputed');
create type public.visibility_level  as enum ('only_me', 'friends', 'groups');
create type public.report_status     as enum ('open', 'reviewing', 'resolved', 'dismissed');
create type public.comment_target    as enum ('photo', 'activity', 'event');
create type public.achievement_rarity as enum ('comum', 'rara', 'epica', 'lendaria');

-- ---------- Função utilitária: updated_at ----------
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- ---------- profiles ----------
create table public.profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  username      text not null unique
                check (username ~ '^[a-z0-9_.]{3,20}$'),
  first_name    text not null default '' check (char_length(first_name) <= 40),
  last_name     text not null default '' check (char_length(last_name) <= 60),
  birth_date    date,
  bio           text check (char_length(bio) <= 280),
  avatar_path   text,
  cover_path    text,
  accent_color  text not null default '#FFB6D5' check (accent_color ~ '^#[0-9A-Fa-f]{6}$'),
  app_background text not null default 'default' check (char_length(app_background) <= 40),
  pinned_achievements text[] not null default '{}' check (cardinality(pinned_achievements) <= 3),
  onboarded     boolean not null default false,
  is_demo       boolean not null default false,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

-- ---------- friendships (amizades e bloqueios) ----------
create table public.friendships (
  id            uuid primary key default gen_random_uuid(),
  requester_id  uuid not null references public.profiles(id) on delete cascade,
  addressee_id  uuid not null references public.profiles(id) on delete cascade,
  status        public.friendship_status not null default 'pending',
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (requester_id <> addressee_id),
  unique (requester_id, addressee_id)
);
create index friendships_addressee_idx on public.friendships(addressee_id);
create trigger friendships_updated_at before update on public.friendships
  for each row execute function public.set_updated_at();

-- ---------- groups ----------
create table public.groups (
  id            uuid primary key default gen_random_uuid(),
  name          text not null check (char_length(name) between 2 and 50),
  description   text check (char_length(description) <= 500),
  rules_text    text check (char_length(rules_text) <= 2000),
  avatar_path   text,
  cover_path    text,
  privacy       public.group_privacy not null default 'private',
  score_multiplier numeric(6,2) not null default 10 check (score_multiplier > 0 and score_multiplier <= 1000),
  -- regras de pontuação padrão do grupo; copiadas para cada farra nova (event_rules)
  scoring_rules jsonb not null default '[]'::jsonb,
  created_by    uuid references public.profiles(id) on delete set null,
  archived_at   timestamptz,
  is_demo       boolean not null default false,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create trigger groups_updated_at before update on public.groups
  for each row execute function public.set_updated_at();

-- ---------- group_members ----------
create table public.group_members (
  group_id   uuid not null references public.groups(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  role       public.member_role not null default 'member',
  joined_at  timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index group_members_user_idx on public.group_members(user_id);

-- ---------- group_invites ----------
create table public.group_invites (
  id              uuid primary key default gen_random_uuid(),
  group_id        uuid not null references public.groups(id) on delete cascade,
  code            text not null unique default upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
  created_by      uuid references public.profiles(id) on delete set null,
  invited_user_id uuid references public.profiles(id) on delete cascade, -- convite direto (busca por username)
  expires_at      timestamptz not null default now() + interval '7 days',
  max_uses        int check (max_uses is null or max_uses > 0),
  uses            int not null default 0,
  revoked_at      timestamptz,
  created_at      timestamptz not null default now()
);
create index group_invites_group_idx on public.group_invites(group_id);
create index group_invites_invited_idx on public.group_invites(invited_user_id);

-- ---------- events (farras) ----------
create table public.events (
  id            uuid primary key default gen_random_uuid(),
  group_id      uuid not null references public.groups(id) on delete cascade,
  created_by    uuid references public.profiles(id) on delete set null,
  name          text not null check (char_length(name) between 2 and 80),
  event_type    public.event_type not null default 'festa',
  description   text check (char_length(description) <= 1000),
  location      text check (char_length(location) <= 120),
  cover_path    text,
  starts_at     timestamptz not null default now(),
  ended_at      timestamptz,
  status        public.event_status not null default 'active',
  score_multiplier numeric(6,2) not null default 10, -- copiado do grupo na criação
  is_demo       boolean not null default false,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (ended_at is null or ended_at >= starts_at)
);
create index events_group_idx on public.events(group_id, starts_at desc);
create index events_active_idx on public.events(status) where status = 'active';
create trigger events_updated_at before update on public.events
  for each row execute function public.set_updated_at();

-- ---------- event_participants ----------
create table public.event_participants (
  event_id   uuid not null references public.events(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  joined_at  timestamptz not null default now(),
  primary key (event_id, user_id)
);
create index event_participants_user_idx on public.event_participants(user_id);

-- ---------- event_rules (regras congeladas de cada farra) ----------
create table public.event_rules (
  id            uuid primary key default gen_random_uuid(),
  event_id      uuid not null references public.events(id) on delete cascade,
  activity_key  text not null check (activity_key ~ '^[a-z0-9_]{2,40}$'),
  label         text not null check (char_length(label) between 1 and 40),
  base_points   numeric(8,2) not null default 0,
  requires_confirmation boolean not null default false,
  is_private    boolean not null default false,   -- ex.: drinks / passar mal: só o próprio usuário vê
  adults_only   boolean not null default false,
  is_custom     boolean not null default false,
  sort_order    int not null default 0,
  created_at    timestamptz not null default now(),
  unique (event_id, activity_key)
);

-- ---------- activities ----------
create table public.activities (
  id          uuid primary key default gen_random_uuid(),
  event_id    uuid not null references public.events(id) on delete cascade,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  rule_id     uuid not null references public.event_rules(id) on delete restrict,
  note        text check (char_length(note) <= 280),
  client_id   uuid not null unique,                 -- evita duplicação (fila offline)
  status      public.activity_status not null default 'valid',
  is_private  boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index activities_event_idx on public.activities(event_id, created_at desc);
create index activities_user_idx on public.activities(user_id, created_at desc);
create trigger activities_updated_at before update on public.activities
  for each row execute function public.set_updated_at();

-- ---------- activity_confirmations ----------
create table public.activity_confirmations (
  id           uuid primary key default gen_random_uuid(),
  activity_id  uuid not null references public.activities(id) on delete cascade,
  confirmer_id uuid not null references public.profiles(id) on delete cascade,
  decision     public.confirmation_decision not null,
  created_at   timestamptz not null default now(),
  unique (activity_id, confirmer_id)
);

-- ---------- score_transactions (livro-razão de pontos; só o servidor escreve) ----------
create table public.score_transactions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  group_id    uuid not null references public.groups(id) on delete cascade,
  event_id    uuid not null references public.events(id) on delete cascade,
  activity_id uuid references public.activities(id) on delete cascade,
  points      numeric(10,2) not null,
  reason      text not null,  -- 'activity' | 'confirmation' | 'undo' | 'admin_correction'
  created_by  uuid references public.profiles(id) on delete set null,
  created_at  timestamptz not null default now()
);
create index score_tx_group_idx on public.score_transactions(group_id, created_at);
create index score_tx_event_idx on public.score_transactions(event_id);
create index score_tx_user_idx  on public.score_transactions(user_id, created_at);

-- ---------- photos ----------
create table public.photos (
  id              uuid primary key default gen_random_uuid(),
  event_id        uuid not null references public.events(id) on delete cascade,
  uploader_id     uuid not null references public.profiles(id) on delete cascade,
  storage_path    text not null unique,
  caption         text check (char_length(caption) <= 280),
  width           int,
  height          int,
  allow_download  boolean not null default false,
  removal_requested_by uuid[] not null default '{}',
  taken_at        timestamptz not null default now(),
  created_at      timestamptz not null default now()
);
create index photos_event_idx on public.photos(event_id, taken_at);

create table public.photo_likes (
  photo_id   uuid not null references public.photos(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (photo_id, user_id)
);

-- ---------- comments ----------
create table public.comments (
  id          uuid primary key default gen_random_uuid(),
  target_type public.comment_target not null,
  target_id   uuid not null,
  event_id    uuid not null references public.events(id) on delete cascade, -- para controle de acesso
  author_id   uuid not null references public.profiles(id) on delete cascade,
  body        text not null check (char_length(body) between 1 and 500),
  created_at  timestamptz not null default now()
);
create index comments_target_idx on public.comments(target_type, target_id, created_at);

-- ---------- notifications ----------
create table public.notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  type       text not null,
  payload    jsonb not null default '{}'::jsonb,
  read_at    timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications(user_id, created_at desc);

-- ---------- achievements ----------
create table public.achievements (
  id          uuid primary key default gen_random_uuid(),
  key         text not null unique,
  name        text not null,
  description text not null,
  rarity      public.achievement_rarity not null default 'comum',
  icon        text not null default 'award',
  sort_order  int not null default 0
);

create table public.user_achievements (
  user_id        uuid not null references public.profiles(id) on delete cascade,
  achievement_id uuid not null references public.achievements(id) on delete cascade,
  event_id       uuid references public.events(id) on delete set null,
  unlocked_at    timestamptz not null default now(),
  primary key (user_id, achievement_id)
);

-- ---------- user_preferences ----------
create table public.user_preferences (
  user_id        uuid primary key references public.profiles(id) on delete cascade,
  notify_ranking boolean not null default true,
  notify_events  boolean not null default true,
  notify_confirmations boolean not null default true,
  notify_photos  boolean not null default true,
  notify_achievements boolean not null default true,
  notify_invites boolean not null default true,
  reduce_motion  boolean not null default false,
  haptics        boolean not null default true,
  updated_at     timestamptz not null default now()
);
create trigger user_preferences_updated_at before update on public.user_preferences
  for each row execute function public.set_updated_at();

-- ---------- privacy_settings ----------
create table public.privacy_settings (
  user_id             uuid primary key references public.profiles(id) on delete cascade,
  stats_visibility    public.visibility_level not null default 'groups',
  profile_visibility  public.visibility_level not null default 'groups',
  allow_photo_sharing boolean not null default true,
  share_location      boolean not null default false,
  updated_at          timestamptz not null default now()
);
create trigger privacy_settings_updated_at before update on public.privacy_settings
  for each row execute function public.set_updated_at();

-- ---------- reports (denúncias) ----------
create table public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('profile','photo','comment','activity','group')),
  target_id   uuid not null,
  reason      text not null check (char_length(reason) between 3 and 1000),
  status      public.report_status not null default 'open',
  created_at  timestamptz not null default now()
);

-- ---------- audit_logs ----------
create table public.audit_logs (
  id         uuid primary key default gen_random_uuid(),
  actor_id   uuid references public.profiles(id) on delete set null,
  group_id   uuid references public.groups(id) on delete cascade,
  event_id   uuid references public.events(id) on delete cascade,
  action     text not null,
  details    jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index audit_logs_group_idx on public.audit_logs(group_id, created_at desc);
