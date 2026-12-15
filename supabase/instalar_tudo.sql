-- =====================================================================
-- FARRA — INSTALAÇÃO COMPLETA DO BANCO (todas as migrações juntas, na ordem)
-- Supabase > SQL Editor > New query > cole TUDO > Run.  Rode só uma vez.
-- =====================================================================

-- >>>>> 20261214000001_schema.sql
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

-- >>>>> 20261214000002_functions.sql
-- =====================================================================
-- FARRA — Migração 2: funções de servidor, gatilhos e regras de pontuação
-- Toda alteração de pontos passa por estas funções (o app nunca grava pontos direto).
-- =====================================================================

-- ---------- Regras de pontuação padrão (valores-base; multiplicador 10x no grupo) ----------
create or replace function public.default_scoring_rules()
returns jsonb language sql immutable as $$
  select '[
    {"activity_key":"chegar","label":"Chegar em alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":1},
    {"activity_key":"fora","label":"Tomar um fora","base_points":-2,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":2},
    {"activity_key":"beijo","label":"Beijar alguém","base_points":5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":3},
    {"activity_key":"selinho","label":"Selinho","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":4},
    {"activity_key":"momento_especial","label":"Momento especial","base_points":10,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":5},
    {"activity_key":"memoria","label":"Memória","base_points":0,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":6},
    {"activity_key":"situacao_negativa","label":"Situação negativa","base_points":0,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":7},
    {"activity_key":"drink","label":"Drink","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":true,"sort_order":8},
    {"activity_key":"shot","label":"Shot","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":true,"sort_order":9},
    {"activity_key":"passar_mal","label":"Passar mal","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":false,"sort_order":10}
  ]'::jsonb
$$;

-- ---------- Ajudantes de permissão (security definer evita recursão no RLS) ----------
create or replace function public.is_adult(p_birth date)
returns boolean language sql immutable as $$
  select p_birth is not null and p_birth <= (current_date - interval '18 years')::date
$$;

create or replace function public.is_group_member(p_group uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from group_members where group_id = p_group and user_id = auth.uid())
$$;

create or replace function public.is_group_admin(p_group uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from group_members
                 where group_id = p_group and user_id = auth.uid() and role in ('owner','admin'))
$$;

create or replace function public.can_view_event(p_event uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from events e join group_members m on m.group_id = e.group_id
                 where e.id = p_event and m.user_id = auth.uid())
$$;

create or replace function public.is_event_participant(p_event uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from event_participants where event_id = p_event and user_id = auth.uid())
$$;

create or replace function public.is_blocked_between(p_a uuid, p_b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from friendships
                 where status = 'blocked'
                   and ((requester_id = p_a and addressee_id = p_b) or (requester_id = p_b and addressee_id = p_a)))
$$;

create or replace function public.shares_group_with(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from group_members a join group_members b on a.group_id = b.group_id
                 where a.user_id = auth.uid() and b.user_id = p_user)
$$;

create or replace function public.is_friend(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from friendships where status = 'accepted'
                 and ((requester_id = auth.uid() and addressee_id = p_user)
                   or (requester_id = p_user and addressee_id = auth.uid())))
$$;

-- ---------- Notificações (respeita preferências do usuário) ----------
create or replace function public.notify(p_user uuid, p_type text, p_payload jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare pref user_preferences;
begin
  if p_user is null then return; end if;
  select * into pref from user_preferences where user_id = p_user;
  if found then
    if (p_type like 'ranking%' and not pref.notify_ranking)
    or (p_type like 'event%' and not pref.notify_events)
    or (p_type like 'confirmation%' and not pref.notify_confirmations)
    or (p_type like 'photo%' and not pref.notify_photos)
    or (p_type like 'achievement%' and not pref.notify_achievements)
    or (p_type like 'invite%' and not pref.notify_invites) then
      return;
    end if;
  end if;
  insert into notifications(user_id, type, payload) values (p_user, p_type, coalesce(p_payload, '{}'::jsonb));
end $$;

-- ---------- Novo usuário: cria perfil, preferências e privacidade ----------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_username text;
  v_base text;
  v_birth date;
  v_first text;
  v_last text;
  i int := 0;
begin
  v_username := lower(nullif(trim(meta->>'username'), ''));
  begin
    v_birth := nullif(meta->>'birth_date', '')::date;
  exception when others then v_birth := null; end;

  if v_birth is not null and not public.is_adult(v_birth) then
    raise exception 'FARRA: é preciso ter 18 anos ou mais' using errcode = 'P0001';
  end if;

  v_first := coalesce(nullif(meta->>'first_name',''), split_part(coalesce(meta->>'full_name', meta->>'name', ''), ' ', 1), '');
  v_last  := coalesce(nullif(meta->>'last_name',''),
                      nullif(trim(substr(coalesce(meta->>'full_name', meta->>'name', ''),
                                         length(split_part(coalesce(meta->>'full_name', meta->>'name', ''), ' ', 1)) + 1)), ''), '');

  if v_username is null or v_username !~ '^[a-z0-9_.]{3,20}$' then
    v_base := regexp_replace(lower(split_part(coalesce(new.email, 'farrista'), '@', 1)), '[^a-z0-9_.]', '', 'g');
    if length(v_base) < 3 then v_base := 'farrista'; end if;
    v_base := substr(v_base, 1, 14);
    v_username := v_base;
    while exists (select 1 from profiles where username = v_username) loop
      i := i + 1;
      v_username := v_base || (floor(random() * 90000) + 10000)::int::text;
      exit when i > 20;
    end loop;
  elsif exists (select 1 from profiles where username = v_username) then
    raise exception 'FARRA: nome de usuário já está em uso' using errcode = 'P0001';
  end if;

  insert into profiles(id, username, first_name, last_name, birth_date, bio, onboarded)
  values (new.id, v_username, left(v_first, 40), left(v_last, 60), v_birth,
          nullif(left(trim(coalesce(meta->>'bio', '')), 280), ''),
          v_birth is not null and nullif(meta->>'username','') is not null);
  insert into user_preferences(user_id) values (new.id);
  insert into privacy_settings(user_id) values (new.id);
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- Proteção de campos do perfil ----------
create or replace function public.profiles_guard()
returns trigger language plpgsql as $$
begin
  if new.id <> old.id then raise exception 'FARRA: campo protegido'; end if;
  new.is_demo := old.is_demo;
  new.created_at := old.created_at;
  new.username := lower(new.username);
  -- data de nascimento: pode ser definida uma vez, depois não muda
  if old.birth_date is not null and new.birth_date is distinct from old.birth_date then
    raise exception 'FARRA: a data de nascimento não pode ser alterada' using errcode = 'P0001';
  end if;
  if new.birth_date is not null and not public.is_adult(new.birth_date) then
    raise exception 'FARRA: é preciso ter 18 anos ou mais' using errcode = 'P0001';
  end if;
  new.onboarded := new.birth_date is not null;
  return new;
end $$;
create trigger profiles_guard before update on public.profiles
  for each row execute function public.profiles_guard();

-- ---------- Conta: nome de usuário, busca e exclusão ----------
create or replace function public.username_available(p_username text)
returns boolean language sql stable security definer set search_path = public as $$
  select lower(p_username) ~ '^[a-z0-9_.]{3,20}$'
     and not exists (select 1 from profiles where username = lower(p_username)
                     and id is distinct from auth.uid())
$$;

create or replace function public.search_profiles(p_query text)
returns table (id uuid, username text, first_name text, last_name text, avatar_path text)
language sql stable security definer set search_path = public as $$
  select p.id, p.username, p.first_name, p.last_name, p.avatar_path
  from profiles p
  where auth.uid() is not null
    and length(trim(p_query)) >= 2
    and p.is_demo = false
    and p.id <> auth.uid()
    and p.username like lower(replace(replace(trim(p_query), '%', ''), '_', '\_')) || '%'
    and not public.is_blocked_between(auth.uid(), p.id)
  order by p.username
  limit 20
$$;

-- Exclui a conta do usuário logado. Fotos no Storage devem ser apagadas antes pelo app.
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
declare uid uuid := auth.uid(); g record; heir uuid;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  perform set_config('farra.ownership_transfer', 'on', true);
  -- transfere a posse dos grupos para outro membro, ou apaga o grupo se ficar vazio
  for g in select group_id from group_members where user_id = uid and role = 'owner' loop
    select user_id into heir from group_members
      where group_id = g.group_id and user_id <> uid
      order by (role = 'admin') desc, joined_at asc limit 1;
    if heir is null then
      delete from groups where id = g.group_id;
    else
      update group_members set role = 'owner' where group_id = g.group_id and user_id = heir;
    end if;
  end loop;
  delete from auth.users where id = uid;
end $$;

-- ---------- Grupos ----------
create or replace function public.groups_before_insert()
returns trigger language plpgsql as $$
begin
  new.created_by := auth.uid();
  new.is_demo := false;
  if new.scoring_rules is null or new.scoring_rules = '[]'::jsonb then
    new.scoring_rules := public.default_scoring_rules();
  end if;
  return new;
end $$;
create trigger groups_before_insert before insert on public.groups
  for each row execute function public.groups_before_insert();

create or replace function public.groups_after_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into group_members(group_id, user_id, role) values (new.id, new.created_by, 'owner');
  insert into audit_logs(actor_id, group_id, action, details)
    values (new.created_by, new.id, 'group.created', jsonb_build_object('name', new.name));
  return new;
end $$;
create trigger groups_after_insert after insert on public.groups
  for each row execute function public.groups_after_insert();

-- Mudanças de configuração que afetam pontos ficam registradas
create or replace function public.groups_audit_update()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.created_by := old.created_by;
  new.is_demo := old.is_demo;
  if new.scoring_rules is distinct from old.scoring_rules
     or new.score_multiplier is distinct from old.score_multiplier then
    insert into audit_logs(actor_id, group_id, action, details)
      values (auth.uid(), new.id, 'group.scoring_changed',
              jsonb_build_object('old_multiplier', old.score_multiplier, 'new_multiplier', new.score_multiplier,
                                 'old_rules', old.scoring_rules, 'new_rules', new.scoring_rules));
  end if;
  if new.archived_at is distinct from old.archived_at then
    insert into audit_logs(actor_id, group_id, action, details)
      values (auth.uid(), new.id, case when new.archived_at is null then 'group.unarchived' else 'group.archived' end, '{}');
  end if;
  return new;
end $$;
create trigger groups_audit_update before update on public.groups
  for each row execute function public.groups_audit_update();

-- Membros: protege o dono e registra mudanças
create or replace function public.group_members_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' then
    if new.group_id <> old.group_id or new.user_id <> old.user_id then
      raise exception 'FARRA: campo protegido';
    end if;
    if (old.role = 'owner' or new.role = 'owner')
       and coalesce(current_setting('farra.ownership_transfer', true), '') <> 'on' then
      raise exception 'FARRA: a posse do grupo não pode ser alterada assim' using errcode = 'P0001';
    end if;
    insert into audit_logs(actor_id, group_id, action, details)
      values (auth.uid(), new.group_id, 'member.role_changed',
              jsonb_build_object('user_id', new.user_id, 'from', old.role, 'to', new.role));
    return new;
  elsif tg_op = 'DELETE' then
    if old.role = 'owner' and auth.uid() is not null
       and coalesce(current_setting('farra.ownership_transfer', true), '') <> 'on'
       and exists (select 1 from groups where id = old.group_id) then
      raise exception 'FARRA: o dono não pode sair do grupo sem transferir a posse' using errcode = 'P0001';
    end if;
    if coalesce(current_setting('farra.ownership_transfer', true), '') = 'on' then
      return old; -- exclusão de conta: sem auditoria (o perfil está sendo apagado)
    end if;
    insert into audit_logs(actor_id, group_id, action, details)
      select auth.uid(), old.group_id,
             case when old.user_id = auth.uid() then 'member.left' else 'member.removed' end,
             jsonb_build_object('user_id', old.user_id)
      where exists (select 1 from groups where id = old.group_id);
    return old;
  end if;
  return new;
end $$;
create trigger group_members_guard before update or delete on public.group_members
  for each row execute function public.group_members_guard();

-- Entrar em um grupo com código de convite (link, código ou QR Code usam o mesmo código)
create or replace function public.join_group_with_code(p_code text)
returns uuid language plpgsql security definer set search_path = public as $$
declare inv group_invites; uid uuid := auth.uid();
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  select * into inv from group_invites where code = upper(trim(p_code)) for update;
  if not found or inv.revoked_at is not null or inv.expires_at < now()
     or (inv.max_uses is not null and inv.uses >= inv.max_uses)
     or (inv.invited_user_id is not null and inv.invited_user_id <> uid) then
    raise exception 'FARRA: convite inválido ou expirado' using errcode = 'P0001';
  end if;
  if exists (select 1 from groups where id = inv.group_id and archived_at is not null) then
    raise exception 'FARRA: este grupo foi arquivado' using errcode = 'P0001';
  end if;
  if exists (select 1 from group_members where group_id = inv.group_id and user_id = uid) then
    return inv.group_id;
  end if;
  insert into group_members(group_id, user_id, role) values (inv.group_id, uid, 'member');
  update group_invites set uses = uses + 1 where id = inv.id;
  insert into audit_logs(actor_id, group_id, action, details)
    values (uid, inv.group_id, 'member.joined', jsonb_build_object('invite_id', inv.id));
  return inv.group_id;
end $$;

-- Prévia do convite (nome do grupo) antes de aceitar
create or replace function public.invite_preview(p_code text)
returns table (group_id uuid, name text, avatar_path text, member_count bigint, valid boolean)
language sql stable security definer set search_path = public as $$
  select g.id, g.name, g.avatar_path,
         (select count(*) from group_members m where m.group_id = g.id),
         (i.revoked_at is null and i.expires_at >= now()
          and (i.max_uses is null or i.uses < i.max_uses)
          and (i.invited_user_id is null or i.invited_user_id = auth.uid())
          and g.archived_at is null)
  from group_invites i join groups g on g.id = i.group_id
  where auth.uid() is not null and i.code = upper(trim(p_code))
$$;

create or replace function public.group_invites_before_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.created_by := auth.uid();
  new.uses := 0;
  new.revoked_at := null;
  if new.expires_at > now() + interval '30 days' then
    new.expires_at := now() + interval '30 days';
  end if;
  return new;
end $$;
create trigger group_invites_before_insert before insert on public.group_invites
  for each row execute function public.group_invites_before_insert();

create or replace function public.group_invites_after_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.invited_user_id is not null then
    perform public.notify(new.invited_user_id, 'invite.received',
      jsonb_build_object('group_id', new.group_id, 'code', new.code,
                         'group_name', (select name from groups where id = new.group_id)));
  end if;
  return new;
end $$;
create trigger group_invites_after_insert after insert on public.group_invites
  for each row execute function public.group_invites_after_insert();

-- ---------- Farras ----------
create or replace function public.events_before_insert()
returns trigger language plpgsql security definer set search_path = public as $$
declare g groups;
begin
  select * into g from groups where id = new.group_id;
  if g.archived_at is not null then
    raise exception 'FARRA: este grupo foi arquivado' using errcode = 'P0001';
  end if;
  new.created_by := auth.uid();
  new.is_demo := false;
  new.score_multiplier := g.score_multiplier;
  if new.starts_at > now() + interval '1 day' then
    raise exception 'FARRA: a data da farra não pode estar no futuro' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger events_before_insert before insert on public.events
  for each row execute function public.events_before_insert();

-- Congela as regras do grupo dentro da farra e coloca o criador como participante
create or replace function public.events_after_insert()
returns trigger language plpgsql security definer set search_path = public as $$
declare r jsonb; m record;
begin
  for r in select * from jsonb_array_elements((select scoring_rules from groups where id = new.group_id)) loop
    insert into event_rules(event_id, activity_key, label, base_points, requires_confirmation,
                            is_private, adults_only, is_custom, sort_order)
    values (new.id, r->>'activity_key', r->>'label', coalesce((r->>'base_points')::numeric, 0),
            coalesce((r->>'requires_confirmation')::boolean, false),
            coalesce((r->>'is_private')::boolean, false),
            coalesce((r->>'adults_only')::boolean, false),
            coalesce((r->>'is_custom')::boolean, false),
            coalesce((r->>'sort_order')::int, 0))
    on conflict (event_id, activity_key) do nothing;
  end loop;
  if new.created_by is not null then
    insert into event_participants(event_id, user_id) values (new.id, new.created_by)
      on conflict do nothing;
  end if;
  for m in select user_id from group_members where group_id = new.group_id and user_id <> new.created_by loop
    perform public.notify(m.user_id, 'event.started',
      jsonb_build_object('event_id', new.id, 'group_id', new.group_id, 'event_name', new.name, 'by', new.created_by));
  end loop;
  return new;
end $$;
create trigger events_after_insert after insert on public.events
  for each row execute function public.events_after_insert();

create or replace function public.events_before_update()
returns trigger language plpgsql as $$
begin
  new.group_id := old.group_id;
  new.created_by := old.created_by;
  new.score_multiplier := old.score_multiplier;
  new.is_demo := old.is_demo;
  if new.status = 'ended' and old.status = 'active' and new.ended_at is null then
    new.ended_at := greatest(now(), new.starts_at);
  end if;
  if new.status = 'active' then new.ended_at := null; end if;
  return new;
end $$;
create trigger events_before_update before update on public.events
  for each row execute function public.events_before_update();

-- Participantes só podem ser membros do grupo da farra
create or replace function public.event_participants_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from events e join group_members m on m.group_id = e.group_id
                 where e.id = new.event_id and m.user_id = new.user_id) then
    raise exception 'FARRA: só membros do grupo podem participar' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger event_participants_guard before insert on public.event_participants
  for each row execute function public.event_participants_guard();

-- Atividade personalizada criada durante a farra
create or replace function public.event_rules_before_insert()
returns trigger language plpgsql as $$
begin
  if not public.is_group_admin((select group_id from events where id = new.event_id)) then
    new.is_custom := true;
    new.requires_confirmation := true;   -- personalizadas criadas por membros precisam de confirmação
    if abs(new.base_points) > 10 then
      raise exception 'FARRA: pontuação personalizada deve ficar entre -10 e +10' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;
create trigger event_rules_before_insert before insert on public.event_rules
  for each row execute function public.event_rules_before_insert();

-- ---------- Pontuação ----------
-- Registra um acontecimento. Idempotente pelo client_id (fila offline não duplica).
create or replace function public.log_activity(
  p_event_id uuid, p_activity_key text, p_client_id uuid, p_note text default null)
returns public.activities language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  ev events;
  rule event_rules;
  act activities;
  v_status activity_status;
  m record;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if p_client_id is null then raise exception 'FARRA: client_id obrigatório'; end if;

  select * into act from activities where client_id = p_client_id;
  if found then
    if act.user_id <> uid then raise exception 'FARRA: registro inválido'; end if;
    return act; -- já registrado (reenvio após reconexão)
  end if;

  select * into ev from events where id = p_event_id;
  if not found then raise exception 'FARRA: farra não encontrada' using errcode = 'P0001'; end if;
  if ev.status <> 'active' then raise exception 'FARRA: esta farra já foi encerrada' using errcode = 'P0001'; end if;
  if not exists (select 1 from event_participants where event_id = ev.id and user_id = uid) then
    raise exception 'FARRA: você não está nesta farra' using errcode = 'P0001';
  end if;

  select * into rule from event_rules where event_id = ev.id and activity_key = p_activity_key;
  if not found then raise exception 'FARRA: atividade desconhecida' using errcode = 'P0001'; end if;

  if rule.adults_only and not exists (select 1 from profiles where id = uid and public.is_adult(birth_date)) then
    raise exception 'FARRA: disponível apenas para maiores de 18 anos' using errcode = 'P0001';
  end if;

  -- proteção contra toques repetidos / spam
  if exists (select 1 from activities where user_id = uid and rule_id = rule.id
             and created_at > now() - interval '3 seconds') then
    raise exception 'FARRA: calma! Você acabou de registrar isso' using errcode = 'P0001';
  end if;
  if (select count(*) from activities where user_id = uid and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'FARRA: muitos registros em pouco tempo' using errcode = 'P0001';
  end if;

  v_status := case when rule.requires_confirmation then 'pending' else 'valid' end;

  insert into activities(event_id, user_id, rule_id, note, client_id, status, is_private)
  values (ev.id, uid, rule.id, left(p_note, 280), p_client_id, v_status, rule.is_private)
  returning * into act;

  if v_status = 'valid' and rule.base_points <> 0 then
    insert into score_transactions(user_id, group_id, event_id, activity_id, points, reason, created_by)
    values (uid, ev.group_id, ev.id, act.id, rule.base_points * ev.score_multiplier, 'activity', uid);
  end if;

  if v_status = 'pending' then
    for m in select user_id from event_participants where event_id = ev.id and user_id <> uid loop
      perform public.notify(m.user_id, 'confirmation.requested',
        jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', rule.label));
    end loop;
  end if;

  return act;
end $$;

-- Amigo confirma, recusa ou contesta um acontecimento especial
create or replace function public.confirm_activity(p_activity_id uuid, p_decision public.confirmation_decision)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); act activities; ev events; rule event_rules;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  select * into act from activities where id = p_activity_id for update;
  if not found then raise exception 'FARRA: registro não encontrado' using errcode = 'P0001'; end if;
  if act.user_id = uid then
    raise exception 'FARRA: você não pode confirmar a própria atividade' using errcode = 'P0001';
  end if;
  if not exists (select 1 from event_participants where event_id = act.event_id and user_id = uid) then
    raise exception 'FARRA: só quem está na farra pode confirmar' using errcode = 'P0001';
  end if;
  if act.status <> 'pending' then
    raise exception 'FARRA: esta atividade não está aguardando confirmação' using errcode = 'P0001';
  end if;

  select * into ev from events where id = act.event_id;
  select * into rule from event_rules where id = act.rule_id;

  insert into activity_confirmations(activity_id, confirmer_id, decision) values (act.id, uid, p_decision);

  if p_decision = 'confirmed' then
    update activities set status = 'confirmed' where id = act.id returning * into act;
    if rule.base_points <> 0 then
      insert into score_transactions(user_id, group_id, event_id, activity_id, points, reason, created_by)
      values (act.user_id, ev.group_id, ev.id, act.id, rule.base_points * ev.score_multiplier, 'confirmation', uid);
    end if;
  elsif p_decision = 'rejected' then
    update activities set status = 'rejected' where id = act.id returning * into act;
  else
    update activities set status = 'disputed' where id = act.id returning * into act;
  end if;

  perform public.notify(act.user_id, 'confirmation.' || p_decision::text,
    jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', rule.label));
  return act;
end $$;

-- Desfaz um registro: o autor (com a farra ativa) ou um administrador do grupo.
-- Nunca apaga histórico: lança uma transação de estorno.
create or replace function public.undo_activity(p_activity_id uuid)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); act activities; ev events; net numeric; is_admin boolean;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  select * into act from activities where id = p_activity_id for update;
  if not found then raise exception 'FARRA: registro não encontrado' using errcode = 'P0001'; end if;
  select * into ev from events where id = act.event_id;
  is_admin := exists (select 1 from group_members where group_id = ev.group_id and user_id = uid and role in ('owner','admin'));

  if not (is_admin or (act.user_id = uid and ev.status = 'active')) then
    raise exception 'FARRA: você não pode desfazer este registro' using errcode = 'P0001';
  end if;
  if act.status in ('cancelled', 'rejected') then return act; end if;

  select coalesce(sum(points), 0) into net from score_transactions where activity_id = act.id;
  if net <> 0 then
    insert into score_transactions(user_id, group_id, event_id, activity_id, points, reason, created_by)
    values (act.user_id, ev.group_id, ev.id, act.id, -net,
            case when act.user_id = uid then 'undo' else 'admin_correction' end, uid);
  end if;
  update activities set status = 'cancelled' where id = act.id returning * into act;

  if act.user_id <> uid then
    insert into audit_logs(actor_id, group_id, event_id, action, details)
    values (uid, ev.group_id, ev.id, 'activity.cancelled_by_admin',
            jsonb_build_object('activity_id', act.id, 'user_id', act.user_id, 'points_reverted', net));
  end if;
  return act;
end $$;

-- Administrador resolve contestação: valida (pontua) ou rejeita
create or replace function public.resolve_activity(p_activity_id uuid, p_accept boolean)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); act activities; ev events; rule event_rules; net numeric;
begin
  select * into act from activities where id = p_activity_id for update;
  if not found then raise exception 'FARRA: registro não encontrado' using errcode = 'P0001'; end if;
  select * into ev from events where id = act.event_id;
  if not exists (select 1 from group_members where group_id = ev.group_id and user_id = uid and role in ('owner','admin')) then
    raise exception 'FARRA: apenas administradores' using errcode = 'P0001';
  end if;
  if act.status not in ('pending', 'disputed') then
    raise exception 'FARRA: nada para resolver aqui' using errcode = 'P0001';
  end if;
  select * into rule from event_rules where id = act.rule_id;
  select coalesce(sum(points), 0) into net from score_transactions where activity_id = act.id;

  if p_accept then
    if rule.base_points * ev.score_multiplier - net <> 0 then
      insert into score_transactions(user_id, group_id, event_id, activity_id, points, reason, created_by)
      values (act.user_id, ev.group_id, ev.id, act.id, rule.base_points * ev.score_multiplier - net, 'admin_correction', uid);
    end if;
    update activities set status = 'confirmed' where id = act.id returning * into act;
  else
    if net <> 0 then
      insert into score_transactions(user_id, group_id, event_id, activity_id, points, reason, created_by)
      values (act.user_id, ev.group_id, ev.id, act.id, -net, 'admin_correction', uid);
    end if;
    update activities set status = 'rejected' where id = act.id returning * into act;
  end if;
  insert into audit_logs(actor_id, group_id, event_id, action, details)
  values (uid, ev.group_id, ev.id, 'activity.dispute_resolved',
          jsonb_build_object('activity_id', act.id, 'accepted', p_accept));
  perform public.notify(act.user_id, 'confirmation.resolved',
    jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'accepted', p_accept));
  return act;
end $$;

-- Administrador corrige o valor de uma regra numa farra: recalcula tudo com estornos/ajustes
create or replace function public.admin_update_event_rule(p_rule_id uuid, p_base_points numeric)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); rule event_rules; ev events; a record; net numeric; target numeric;
begin
  select * into rule from event_rules where id = p_rule_id for update;
  if not found then raise exception 'FARRA: regra não encontrada' using errcode = 'P0001'; end if;
  select * into ev from events where id = rule.event_id;
  if not exists (select 1 from group_members where group_id = ev.group_id and user_id = uid and role in ('owner','admin')) then
    raise exception 'FARRA: apenas administradores' using errcode = 'P0001';
  end if;
  update event_rules set base_points = p_base_points where id = rule.id;
  target := p_base_points * ev.score_multiplier;
  for a in select id, user_id from activities where rule_id = rule.id and status in ('valid','confirmed') loop
    select coalesce(sum(points), 0) into net from score_transactions where activity_id = a.id;
    if target - net <> 0 then
      insert into score_transactions(user_id, group_id, event_id, activity_id, points, reason, created_by)
      values (a.user_id, ev.group_id, ev.id, a.id, target - net, 'admin_correction', uid);
    end if;
  end loop;
  insert into audit_logs(actor_id, group_id, event_id, action, details)
  values (uid, ev.group_id, ev.id, 'rule.points_changed',
          jsonb_build_object('rule_id', rule.id, 'activity_key', rule.activity_key,
                             'old', rule.base_points, 'new', p_base_points));
end $$;

-- ---------- Rankings ----------
create or replace function public.event_ranking(p_event_id uuid)
returns table (user_id uuid, username text, first_name text, last_name text, avatar_path text,
               points numeric, rank_position bigint)
language sql stable security definer set search_path = public as $$
  select p.id, p.username, p.first_name, p.last_name, p.avatar_path,
         coalesce(sum(t.points), 0) as points,
         rank() over (order by coalesce(sum(t.points), 0) desc) as rank_position
  from event_participants ep
  join profiles p on p.id = ep.user_id
  left join score_transactions t on t.event_id = ep.event_id and t.user_id = ep.user_id
  where ep.event_id = p_event_id and public.can_view_event(p_event_id)
  group by p.id
  order by points desc, p.username
$$;

create or replace function public.group_ranking(p_group_id uuid, p_from timestamptz default null, p_to timestamptz default null)
returns table (user_id uuid, username text, first_name text, last_name text, avatar_path text,
               points numeric, events_count bigint, rank_position bigint)
language sql stable security definer set search_path = public as $$
  select p.id, p.username, p.first_name, p.last_name, p.avatar_path,
         coalesce(sum(t.points), 0) as points,
         (select count(*) from event_participants ep join events e on e.id = ep.event_id
            where ep.user_id = p.id and e.group_id = p_group_id
              and (p_from is null or e.starts_at >= p_from) and (p_to is null or e.starts_at < p_to)) as events_count,
         rank() over (order by coalesce(sum(t.points), 0) desc) as rank_position
  from group_members gm
  join profiles p on p.id = gm.user_id
  left join score_transactions t on t.group_id = gm.group_id and t.user_id = gm.user_id
       and (p_from is null or t.created_at >= p_from) and (p_to is null or t.created_at < p_to)
  where gm.group_id = p_group_id and public.is_group_member(p_group_id)
  group by p.id
  order by points desc, p.username
$$;

-- Ranking "geral": pessoas que dividem grupo com você, contando só pontos de grupos em comum com você
create or replace function public.circle_ranking(p_from timestamptz default null, p_to timestamptz default null)
returns table (user_id uuid, username text, first_name text, last_name text, avatar_path text,
               points numeric, rank_position bigint)
language sql stable security definer set search_path = public as $$
  with my_groups as (select group_id from group_members where user_id = auth.uid()),
  people as (select distinct gm.user_id from group_members gm where gm.group_id in (select group_id from my_groups)
             union select auth.uid())
  select p.id, p.username, p.first_name, p.last_name, p.avatar_path,
         coalesce(sum(t.points), 0) as points,
         rank() over (order by coalesce(sum(t.points), 0) desc) as rank_position
  from people x
  join profiles p on p.id = x.user_id
  left join score_transactions t on t.user_id = p.id
       and t.group_id in (select group_id from my_groups)
       and (p_from is null or t.created_at >= p_from) and (p_to is null or t.created_at < p_to)
  where auth.uid() is not null
  group by p.id
  order by points desc, p.username
$$;

-- Números do card principal da Home
create or replace function public.my_home_stats()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  tz text := 'America/Sao_Paulo';
  month_start timestamptz := date_trunc('month', now() at time zone tz) at time zone tz;
  total numeric; pos_all bigint; pos_month bigint; n_events bigint; streak int := 0;
  wk date; active_event uuid;
begin
  if uid is null then return null; end if;
  select coalesce(sum(t.points),0) into total from score_transactions t
    where t.user_id = uid and t.group_id in (select group_id from group_members where user_id = uid);
  select rank_position into pos_all from public.circle_ranking(null, null) where user_id = uid;
  select rank_position into pos_month from public.circle_ranking(month_start, null) where user_id = uid;
  select count(*) into n_events from event_participants where user_id = uid;

  -- sequência de fins de semana seguidos com farra (semana atual conta se já teve)
  wk := date_trunc('week', now() at time zone tz)::date;
  if not exists (select 1 from event_participants ep join events e on e.id = ep.event_id
                 where ep.user_id = uid and date_trunc('week', e.starts_at at time zone tz)::date = wk) then
    wk := wk - 7;
  end if;
  while exists (select 1 from event_participants ep join events e on e.id = ep.event_id
                where ep.user_id = uid and date_trunc('week', e.starts_at at time zone tz)::date = wk) loop
    streak := streak + 1;
    wk := wk - 7;
    exit when streak > 520;
  end loop;

  select e.id into active_event from events e join event_participants ep on ep.event_id = e.id
    where ep.user_id = uid and e.status = 'active' order by e.starts_at desc limit 1;

  return jsonb_build_object('total_points', total, 'position_all', pos_all, 'position_month', pos_month,
                            'events_count', n_events, 'weekend_streak', streak, 'active_event_id', active_event);
end $$;

-- >>>>> 20261214000003_rls.sql
-- =====================================================================
-- FARRA — Migração 3: segurança (Row Level Security)
-- Tudo é privado por padrão. Ninguém sem login lê nada.
-- Pontos, atividades e confirmações só mudam pelas funções da migração 2.
-- =====================================================================

-- Ninguém anônimo acessa tabelas do app
revoke all on all tables in schema public from anon;
revoke execute on all functions in schema public from anon, public;
grant execute on all functions in schema public to authenticated;
-- função interna: só o servidor pode criar notificações
revoke execute on function public.notify(uuid, text, jsonb) from authenticated;
-- a tela de cadastro (ainda sem login) verifica se o nome de usuário está livre
grant execute on function public.username_available(text) to anon;

alter table public.profiles               enable row level security;
alter table public.friendships            enable row level security;
alter table public.groups                 enable row level security;
alter table public.group_members          enable row level security;
alter table public.group_invites          enable row level security;
alter table public.events                 enable row level security;
alter table public.event_participants     enable row level security;
alter table public.event_rules            enable row level security;
alter table public.activities             enable row level security;
alter table public.activity_confirmations enable row level security;
alter table public.score_transactions     enable row level security;
alter table public.photos                 enable row level security;
alter table public.photo_likes            enable row level security;
alter table public.comments               enable row level security;
alter table public.notifications          enable row level security;
alter table public.achievements           enable row level security;
alter table public.user_achievements      enable row level security;
alter table public.user_preferences       enable row level security;
alter table public.privacy_settings       enable row level security;
alter table public.reports                enable row level security;
alter table public.audit_logs             enable row level security;

-- ---------- profiles ----------
create policy "perfil: ver o próprio, amigos e quem divide grupo" on public.profiles
  for select to authenticated using (
    id = auth.uid()
    or ((public.shares_group_with(id) or public.is_friend(id))
        and not public.is_blocked_between(auth.uid(), id)));
create policy "perfil: editar o próprio" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
-- inserção só pelo gatilho de cadastro; exclusão só por delete_my_account()

-- ---------- friendships ----------
create policy "amizade: ver as minhas" on public.friendships
  for select to authenticated using (auth.uid() in (requester_id, addressee_id));
create policy "amizade: pedir ou bloquear" on public.friendships
  for insert to authenticated with check (requester_id = auth.uid() and status in ('pending','blocked'));
create policy "amizade: aceitar (destinatário) ou bloquear (quem pediu)" on public.friendships
  for update to authenticated
  using (auth.uid() in (requester_id, addressee_id))
  with check ((addressee_id = auth.uid() and status = 'accepted')
           or (requester_id = auth.uid() and status = 'blocked'));
create policy "amizade: desfazer" on public.friendships
  for delete to authenticated using (auth.uid() in (requester_id, addressee_id));

-- ---------- groups ----------
create policy "grupo: membros veem" on public.groups
  for select to authenticated using (public.is_group_member(id));
create policy "grupo: qualquer usuário cria" on public.groups
  for insert to authenticated with check (auth.uid() is not null);
create policy "grupo: admins editam" on public.groups
  for update to authenticated using (public.is_group_admin(id)) with check (public.is_group_admin(id));
create policy "grupo: dono exclui" on public.groups
  for delete to authenticated using (exists (select 1 from public.group_members
    where group_id = id and user_id = auth.uid() and role = 'owner'));

-- ---------- group_members ----------
create policy "membros: membros veem a lista" on public.group_members
  for select to authenticated using (public.is_group_member(group_id));
create policy "membros: admins adicionam" on public.group_members
  for insert to authenticated with check (public.is_group_admin(group_id) and role <> 'owner');
create policy "membros: admins mudam papel" on public.group_members
  for update to authenticated using (public.is_group_admin(group_id)) with check (public.is_group_admin(group_id));
create policy "membros: sair ou admin remove" on public.group_members
  for delete to authenticated using (user_id = auth.uid() or (public.is_group_admin(group_id) and role <> 'owner'));

-- ---------- group_invites ----------
create policy "convites: admins e convidado veem" on public.group_invites
  for select to authenticated using (public.is_group_admin(group_id) or invited_user_id = auth.uid());
create policy "convites: admins criam" on public.group_invites
  for insert to authenticated with check (public.is_group_admin(group_id));
create policy "convites: admins revogam" on public.group_invites
  for update to authenticated using (public.is_group_admin(group_id)) with check (public.is_group_admin(group_id));
create policy "convites: admins apagam" on public.group_invites
  for delete to authenticated using (public.is_group_admin(group_id));

-- ---------- events ----------
create policy "farras: membros do grupo veem" on public.events
  for select to authenticated using (public.is_group_member(group_id));
create policy "farras: membros criam" on public.events
  for insert to authenticated with check (public.is_group_member(group_id));
create policy "farras: criador ou admin edita/encerra" on public.events
  for update to authenticated
  using (created_by = auth.uid() or public.is_group_admin(group_id))
  with check (created_by = auth.uid() or public.is_group_admin(group_id));
create policy "farras: admin exclui" on public.events
  for delete to authenticated using (public.is_group_admin(group_id));

-- ---------- event_participants ----------
create policy "participantes: membros veem" on public.event_participants
  for select to authenticated using (public.can_view_event(event_id));
create policy "participantes: entrar ou ser adicionado por quem está na farra" on public.event_participants
  for insert to authenticated with check (
    public.can_view_event(event_id) and (user_id = auth.uid() or public.is_event_participant(event_id)));
create policy "participantes: sair ou admin remove" on public.event_participants
  for delete to authenticated using (
    user_id = auth.uid()
    or public.is_group_admin((select group_id from public.events where id = event_id)));

-- ---------- event_rules ----------
create policy "regras: membros veem" on public.event_rules
  for select to authenticated using (public.can_view_event(event_id));
create policy "regras: participantes criam atividade personalizada" on public.event_rules
  for insert to authenticated with check (public.is_event_participant(event_id));
-- alterar pontos de regra só via admin_update_event_rule()

-- ---------- activities ----------
create policy "atividades: membros veem (privadas só o dono)" on public.activities
  for select to authenticated using (
    public.can_view_event(event_id) and (is_private = false or user_id = auth.uid()));
-- inserção/alteração só por log_activity / confirm_activity / undo_activity / resolve_activity

-- ---------- activity_confirmations ----------
create policy "confirmações: membros veem" on public.activity_confirmations
  for select to authenticated using (
    public.can_view_event((select event_id from public.activities where id = activity_id)));

-- ---------- score_transactions ----------
create policy "pontos: membros do grupo veem" on public.score_transactions
  for select to authenticated using (public.is_group_member(group_id));
-- sem políticas de escrita: o app não consegue mexer nos pontos

-- ---------- photos ----------
create policy "fotos: membros veem" on public.photos
  for select to authenticated using (public.can_view_event(event_id));
create policy "fotos: participantes enviam" on public.photos
  for insert to authenticated with check (uploader_id = auth.uid() and public.is_event_participant(event_id));
create policy "fotos: autor edita legenda" on public.photos
  for update to authenticated using (uploader_id = auth.uid()) with check (uploader_id = auth.uid());
create policy "fotos: autor ou admin apaga" on public.photos
  for delete to authenticated using (
    uploader_id = auth.uid()
    or public.is_group_admin((select group_id from public.events where id = event_id)));

create policy "curtidas: membros veem" on public.photo_likes
  for select to authenticated using (
    public.can_view_event((select event_id from public.photos where id = photo_id)));
create policy "curtidas: curtir" on public.photo_likes
  for insert to authenticated with check (
    user_id = auth.uid() and public.can_view_event((select event_id from public.photos where id = photo_id)));
create policy "curtidas: descurtir" on public.photo_likes
  for delete to authenticated using (user_id = auth.uid());

-- ---------- comments ----------
create policy "comentários: membros veem" on public.comments
  for select to authenticated using (public.can_view_event(event_id));
create policy "comentários: membros comentam" on public.comments
  for insert to authenticated with check (author_id = auth.uid() and public.can_view_event(event_id));
create policy "comentários: autor ou admin apaga" on public.comments
  for delete to authenticated using (
    author_id = auth.uid()
    or public.is_group_admin((select group_id from public.events where id = event_id)));

-- ---------- notifications ----------
create policy "notificações: só as minhas" on public.notifications
  for select to authenticated using (user_id = auth.uid());
create policy "notificações: marcar como lida" on public.notifications
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "notificações: apagar" on public.notifications
  for delete to authenticated using (user_id = auth.uid());

-- ---------- achievements ----------
create policy "conquistas: catálogo visível" on public.achievements
  for select to authenticated using (true);
create policy "conquistas do usuário: próprias e de quem divide grupo" on public.user_achievements
  for select to authenticated using (user_id = auth.uid() or public.shares_group_with(user_id));

-- ---------- user_preferences / privacy_settings ----------
create policy "preferências: só as minhas" on public.user_preferences
  for select to authenticated using (user_id = auth.uid());
create policy "preferências: editar as minhas" on public.user_preferences
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "privacidade: só a minha" on public.privacy_settings
  for select to authenticated using (user_id = auth.uid());
create policy "privacidade: editar a minha" on public.privacy_settings
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- reports ----------
create policy "denúncias: criar" on public.reports
  for insert to authenticated with check (reporter_id = auth.uid() and status = 'open');
create policy "denúncias: ver as minhas" on public.reports
  for select to authenticated using (reporter_id = auth.uid());

-- ---------- audit_logs ----------
create policy "auditoria: membros do grupo veem" on public.audit_logs
  for select to authenticated using (group_id is not null and public.is_group_member(group_id));

-- >>>>> 20261214000004_storage_realtime_seed.sql
-- =====================================================================
-- FARRA — Migração 4: armazenamento de imagens, tempo real e conquistas
-- =====================================================================

-- ---------- Storage ----------
-- avatars: fotos de perfil e capas (leitura para usuários logados via URL pública com caminho aleatório)
-- group-media: foto e capa de grupos
-- event-photos: fotos das farras — PRIVADO, só membros do grupo, acesso por URL temporária
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('avatars', 'avatars', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('group-media', 'group-media', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('event-photos', 'event-photos', false, 15728640, array['image/jpeg','image/png','image/webp','image/heic'])
on conflict (id) do nothing;

-- avatars/<user_id>/arquivo
create policy "avatars: enviar na própria pasta" on storage.objects
  for insert to authenticated with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: atualizar na própria pasta" on storage.objects
  for update to authenticated using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: apagar na própria pasta" on storage.objects
  for delete to authenticated using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: listar a própria pasta" on storage.objects
  for select to authenticated using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- group-media/<group_id>/arquivo
create policy "group-media: admins enviam" on storage.objects
  for insert to authenticated with check (bucket_id = 'group-media' and public.is_group_admin(((storage.foldername(name))[1])::uuid));
create policy "group-media: admins atualizam" on storage.objects
  for update to authenticated using (bucket_id = 'group-media' and public.is_group_admin(((storage.foldername(name))[1])::uuid));
create policy "group-media: admins apagam" on storage.objects
  for delete to authenticated using (bucket_id = 'group-media' and public.is_group_admin(((storage.foldername(name))[1])::uuid));

-- event-photos/<event_id>/<user_id>/arquivo
create policy "event-photos: membros veem" on storage.objects
  for select to authenticated using (bucket_id = 'event-photos' and public.can_view_event(((storage.foldername(name))[1])::uuid));
create policy "event-photos: participantes enviam na própria pasta" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'event-photos'
    and public.is_event_participant(((storage.foldername(name))[1])::uuid)
    and (storage.foldername(name))[2] = auth.uid()::text);
create policy "event-photos: autor apaga" on storage.objects
  for delete to authenticated using (bucket_id = 'event-photos' and (storage.foldername(name))[2] = auth.uid()::text);

-- ---------- Realtime ----------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table
      public.activities, public.score_transactions, public.notifications,
      public.event_participants, public.events, public.photos, public.activity_confirmations;
  end if;
end $$;

-- ---------- Catálogo de conquistas ----------
insert into public.achievements(key, name, description, rarity, icon, sort_order) values
  ('estreante',        'Estreante',         'Participar da primeira farra',                 'comum',    'sparkles', 1),
  ('veterano',         'Veterano',          'Participar de 25 farras',                      'rara',     'medal',    2),
  ('lenda',            'Lenda',             'Participar de 100 farras',                     'lendaria', 'gem',      3),
  ('rei_da_noite',     'Rei da Noite',      'Vencer uma farra',                             'comum',    'crown',    4),
  ('tricampeao',       'Tricampeão',        'Vencer três farras consecutivas',              'epica',    'trophy',   5),
  ('dono_do_podio',    'Dono do Pódio',     'Subir ao pódio dez vezes',                     'rara',     'award',    6),
  ('fotografo_oficial','Fotógrafo Oficial', 'Compartilhar 50 fotos autorizadas',            'rara',     'camera',   7),
  ('organizador',      'Organizador',       'Criar dez eventos',                            'rara',     'calendar', 8),
  ('dupla_dinamica',   'Dupla Dinâmica',    'Participar de dez farras com o mesmo amigo',   'epica',    'users',    9),
  ('inesquecivel',     'Inesquecível',      'Registrar 100 memórias',                       'epica',    'heart',    10),
  ('rei_do_mes',       'Rei do Mês',        'Terminar o mês na primeira posição',           'epica',    'calendar-check', 11),
  ('hall_da_fama',     'Hall da Fama',      'Vencer o ranking anual',                       'lendaria', 'star',     12)
on conflict (key) do nothing;

-- >>>>> 20261214000005_group_ownership.sql
-- =====================================================================
-- FARRA — Migração 5: transferir a posse de um grupo
-- =====================================================================
create or replace function public.transfer_group_ownership(p_group_id uuid, p_new_owner uuid)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if not exists (select 1 from group_members where group_id = p_group_id and user_id = uid and role = 'owner') then
    raise exception 'FARRA: só o dono pode passar a posse' using errcode = 'P0001';
  end if;
  if p_new_owner = uid or not exists (select 1 from group_members where group_id = p_group_id and user_id = p_new_owner) then
    raise exception 'FARRA: escolha outro membro do grupo' using errcode = 'P0001';
  end if;
  perform set_config('farra.ownership_transfer', 'on', true);
  update group_members set role = 'owner' where group_id = p_group_id and user_id = p_new_owner;
  update group_members set role = 'admin' where group_id = p_group_id and user_id = uid;
  perform set_config('farra.ownership_transfer', '', true);
  insert into audit_logs(actor_id, group_id, action, details)
    values (uid, p_group_id, 'group.ownership_transferred', jsonb_build_object('to', p_new_owner));
end $$;

revoke execute on function public.transfer_group_ownership(uuid, uuid) from anon, public;
grant execute on function public.transfer_group_ownership(uuid, uuid) to authenticated;

-- Grupo arquivado não gera convites
create or replace function public.group_invites_before_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from groups where id = new.group_id and archived_at is not null) then
    raise exception 'FARRA: este grupo foi arquivado' using errcode = 'P0001';
  end if;
  new.created_by := auth.uid();
  new.uses := 0;
  new.revoked_at := null;
  if new.expires_at > now() + interval '30 days' then
    new.expires_at := now() + interval '30 days';
  end if;
  return new;
end $$;

-- >>>>> 20261214000006_event_help.sql
-- =====================================================================
-- FARRA — Migração 6: pedir ajuda discretamente durante a farra
-- Não registra nada público, não tira pontos. Só avisa o amigo escolhido.
-- =====================================================================
create or replace function public.ask_for_help(p_event_id uuid, p_friend_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if not exists (select 1 from event_participants where event_id = p_event_id and user_id = uid)
     or not exists (select 1 from event_participants where event_id = p_event_id and user_id = p_friend_id)
     or p_friend_id = uid then
    raise exception 'FARRA: escolha alguém que está na farra' using errcode = 'P0001';
  end if;
  if exists (select 1 from notifications where user_id = p_friend_id and type = 'help.requested'
             and payload->>'from' = uid::text and created_at > now() - interval '1 minute') then
    return; -- já avisado agora há pouco
  end if;
  -- ignora preferências: pedido de ajuda sempre chega
  insert into notifications(user_id, type, payload)
  values (p_friend_id, 'help.requested', jsonb_build_object('event_id', p_event_id, 'from', uid,
          'from_name', (select coalesce(nullif(first_name, ''), username) from profiles where id = uid)));
end $$;

revoke execute on function public.ask_for_help(uuid, uuid) from anon, public;
grant execute on function public.ask_for_help(uuid, uuid) to authenticated;

-- >>>>> 20261214000007_ranking_by_event_date.sql
-- =====================================================================
-- FARRA — Migração 7: rankings por período usam a DATA DA FARRA
-- (uma farra antiga registrada hoje conta no mês em que aconteceu)
-- =====================================================================
create or replace function public.group_ranking(p_group_id uuid, p_from timestamptz default null, p_to timestamptz default null)
returns table (user_id uuid, username text, first_name text, last_name text, avatar_path text,
               points numeric, events_count bigint, rank_position bigint)
language sql stable security definer set search_path = public as $$
  select p.id, p.username, p.first_name, p.last_name, p.avatar_path,
         coalesce(sum(t.points), 0) as points,
         (select count(*) from event_participants ep join events e on e.id = ep.event_id
            where ep.user_id = p.id and e.group_id = p_group_id
              and (p_from is null or e.starts_at >= p_from) and (p_to is null or e.starts_at < p_to)) as events_count,
         rank() over (order by coalesce(sum(t.points), 0) desc) as rank_position
  from group_members gm
  join profiles p on p.id = gm.user_id
  left join (score_transactions t join events e on e.id = t.event_id)
       on t.group_id = gm.group_id and t.user_id = gm.user_id
       and (p_from is null or e.starts_at >= p_from) and (p_to is null or e.starts_at < p_to)
  where gm.group_id = p_group_id and public.is_group_member(p_group_id)
  group by p.id
  order by points desc, p.username
$$;

create or replace function public.circle_ranking(p_from timestamptz default null, p_to timestamptz default null)
returns table (user_id uuid, username text, first_name text, last_name text, avatar_path text,
               points numeric, rank_position bigint)
language sql stable security definer set search_path = public as $$
  with my_groups as (select group_id from group_members where user_id = auth.uid()),
  people as (select distinct gm.user_id from group_members gm where gm.group_id in (select group_id from my_groups)
             union select auth.uid())
  select p.id, p.username, p.first_name, p.last_name, p.avatar_path,
         coalesce(sum(t.points), 0) as points,
         rank() over (order by coalesce(sum(t.points), 0) desc) as rank_position
  from people x
  join profiles p on p.id = x.user_id
  left join (score_transactions t join events e on e.id = t.event_id)
       on t.user_id = p.id
       and t.group_id in (select group_id from my_groups)
       and (p_from is null or e.starts_at >= p_from) and (p_to is null or e.starts_at < p_to)
  where auth.uid() is not null
  group by p.id
  order by points desc, p.username
$$;

-- >>>>> 20261214000008_photos.sql
-- =====================================================================
-- FARRA — Migração 8: fotos (pedido de remoção e aviso de foto nova)
-- =====================================================================

-- Quem aparece numa foto pode pedir para o autor apagá-la (sem expor publicamente)
create or replace function public.request_photo_removal(p_photo_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); ph photos;
begin
  select * into ph from photos where id = p_photo_id;
  if not found or not public.can_view_event(ph.event_id) then
    raise exception 'FARRA: foto não encontrada' using errcode = 'P0001';
  end if;
  if ph.uploader_id = uid then
    raise exception 'FARRA: a foto é sua, é só apagar' using errcode = 'P0001';
  end if;
  if uid = any(ph.removal_requested_by) then return; end if;
  update photos set removal_requested_by = array_append(removal_requested_by, uid) where id = ph.id;
  perform public.notify(ph.uploader_id, 'photo.removal_requested',
    jsonb_build_object('photo_id', ph.id, 'event_id', ph.event_id));
end $$;

revoke execute on function public.request_photo_removal(uuid) from anon, public;
grant execute on function public.request_photo_removal(uuid) to authenticated;

-- Autor não mexe na lista de pedidos de remoção nem troca a foto de farra/arquivo
create or replace function public.photos_guard()
returns trigger language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    new.removal_requested_by := '{}';
    if split_part(new.storage_path, '/', 1) <> new.event_id::text
       or split_part(new.storage_path, '/', 2) <> new.uploader_id::text then
      raise exception 'FARRA: caminho de foto inválido' using errcode = 'P0001';
    end if;
    if (select count(*) from photos where uploader_id = new.uploader_id and created_at > now() - interval '1 minute') >= 30 then
      raise exception 'FARRA: muitas fotos em pouco tempo, espere um minuto' using errcode = 'P0001';
    end if;
  else
    new.event_id := old.event_id;
    new.uploader_id := old.uploader_id;
    new.storage_path := old.storage_path;
    if current_user = 'authenticated' then new.removal_requested_by := old.removal_requested_by; end if;
  end if;
  return new;
end $$;
drop trigger if exists photos_guard on public.photos;
create trigger photos_guard before insert or update on public.photos
  for each row execute function public.photos_guard();

-- Aviso de foto nova (no máximo 1 aviso a cada 15 min por autor, para não virar spam)
create or replace function public.photos_after_insert()
returns trigger language plpgsql security definer set search_path = public as $$
declare m record;
begin
  for m in select user_id from event_participants where event_id = new.event_id and user_id <> new.uploader_id loop
    if not exists (select 1 from notifications where user_id = m.user_id and type = 'photo.new'
                   and payload->>'by' = new.uploader_id::text and created_at > now() - interval '15 minutes') then
      perform public.notify(m.user_id, 'photo.new',
        jsonb_build_object('event_id', new.event_id, 'by', new.uploader_id, 'photo_id', new.id));
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists photos_after_insert on public.photos;
create trigger photos_after_insert after insert on public.photos
  for each row execute function public.photos_after_insert();

-- >>>>> 20261214000009_data_api_grants.sql
-- =====================================================================
-- FARRA — Migração 9: liberar as tabelas para o app (Data API)
-- Projetos novos do Supabase não liberam mais as tabelas automaticamente
-- para os usuários logados. Sem isto, o app recebe "permission denied"
-- (erro 42501) ao ler qualquer tabela, inclusive o próprio perfil.
-- A proteção de verdade continua sendo o RLS (migração 3): esta liberação
-- só deixa o app perguntar; as regras de cada tabela decidem o que ele vê.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public grant usage, select on sequences to authenticated;
-- quem não está logado continua sem acesso a nenhuma tabela
revoke all on all tables in schema public from anon;

-- >>>>> 20261214000010_event_end_time.sql
-- =====================================================================
-- FARRA — Migração 10: horário de término e encerramento automático
-- Toda farra nova diz até que horas vai. Passou do horário, ela encerra
-- sozinha: o banco recusa registros novos e marca a farra como encerrada.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
alter table public.events add column if not exists ends_at timestamptz;
alter table public.events drop constraint if exists events_ends_at_check;
alter table public.events add constraint events_ends_at_check
  check (ends_at is null or (ends_at > starts_at and ends_at <= starts_at + interval '24 hours'));
create index if not exists events_ends_at_idx on public.events(ends_at) where status = 'active';

-- Encerra todas as farras que já passaram do horário. Só mexe em farras vencidas,
-- então qualquer pessoa logada pode chamar (o app chama ao abrir a farra).
create or replace function public.close_expired_events()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update events
     set status = 'ended', ended_at = greatest(ends_at, starts_at)
   where status = 'active' and ends_at is not null and ends_at <= now();
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.close_expired_events() from anon, public;
grant execute on function public.close_expired_events() to authenticated;

-- Depois do horário ninguém registra mais nada, mesmo antes da farra ser marcada como encerrada
create or replace function public.activities_event_open()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from events where id = new.event_id and ends_at is not null and ends_at <= now()) then
    raise exception 'FARRA: esta farra já acabou (passou do horário de término)' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke execute on function public.activities_event_open() from anon, public;
drop trigger if exists activities_event_open on public.activities;
create trigger activities_event_open before insert on public.activities
  for each row execute function public.activities_event_open();

-- Relógio do banco: a cada minuto encerra as farras vencidas (se o pg_cron existir).
-- Sem pg_cron o app continua encerrando sozinho quando alguém abre a farra ou o início.
do $$
begin
  create extension if not exists pg_cron;
  perform cron.schedule('farra-encerrar-no-horario', '* * * * *', 'select public.close_expired_events()');
exception when others then
  raise notice 'pg_cron indisponível (%). O app encerra a farra quando alguém abrir.', sqlerrm;
end $$;

-- liberação para o app (projetos novos do Supabase exigem)
grant select, insert, update, delete on all tables in schema public to authenticated;

-- >>>>> 20261214000011_new_activities.sql
-- =====================================================================
-- FARRA — Migração 11: novas atividades
-- Saem: "Memória" e "Situação negativa" (não valiam pontos).
-- Entram (pontos já com o multiplicador 10x): Final feliz +70 (precisa de um
-- amigo confirmar), Fechar a festa +5, Dar PT −50, Perder celular, chave ou carteira −40.
-- Vale para os grupos que já existem e para as farras ao vivo agora.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
create or replace function public.default_scoring_rules()
returns jsonb language sql immutable as $$
  select '[
    {"activity_key":"chegar","label":"Chegar em alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":1},
    {"activity_key":"fora","label":"Tomar um fora","base_points":-2,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":2},
    {"activity_key":"beijo","label":"Beijar alguém","base_points":5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":3},
    {"activity_key":"selinho","label":"Selinho","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":4},
    {"activity_key":"momento_especial","label":"Momento especial","base_points":10,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":5},
    {"activity_key":"final_feliz","label":"Final feliz","base_points":7,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":6},
    {"activity_key":"fechar_festa","label":"Fechar a festa","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":7},
    {"activity_key":"dar_pt","label":"Dar PT","base_points":-5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":8},
    {"activity_key":"perder_coisa","label":"Perder celular, chave ou carteira","base_points":-4,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":9},
    {"activity_key":"drink","label":"Drink","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":true,"sort_order":10},
    {"activity_key":"shot","label":"Shot","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":true,"sort_order":11},
    {"activity_key":"passar_mal","label":"Passar mal","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":false,"sort_order":12}
  ]'::jsonb
$$;

-- Correção: a regra "personalizada precisa de confirmação" só vale quando um membro
-- cria uma atividade pelo app. Antes ela também pegava as atividades padrão quando
-- quem começava a farra não era admin (aí tudo ficava "aguardando confirmação").
create or replace function public.event_rules_before_insert()
returns trigger language plpgsql as $$
begin
  if current_user = 'authenticated'
     and not public.is_group_admin((select group_id from events where id = new.event_id)) then
    new.is_custom := true;
    new.requires_confirmation := true;   -- personalizadas criadas por membros precisam de confirmação
    if abs(new.base_points) > 10 then
      raise exception 'FARRA: pontuação personalizada deve ficar entre -10 e +10' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;

-- conserta as farras ao vivo que pegaram esse problema
update public.event_rules er
   set is_custom = false,
       requires_confirmation = (d.r->>'requires_confirmation')::boolean
  from public.events e, jsonb_array_elements(public.default_scoring_rules()) d(r)
 where e.id = er.event_id and e.status = 'active'
   and d.r->>'activity_key' = er.activity_key and d.r->>'label' = er.label and er.is_custom;

-- Grupos que já existem: tira as duas antigas, põe as novas (sem duplicar) e reordena
update public.groups g
   set scoring_rules = (
     select coalesce(jsonb_agg(r order by coalesce((r->>'sort_order')::int, 99)), '[]'::jsonb)
     from (
       select case when d.r is not null then jsonb_set(x, '{sort_order}', d.r->'sort_order') else x end as r
       from jsonb_array_elements(g.scoring_rules) x
       left join jsonb_array_elements(public.default_scoring_rules()) d(r) on d.r->>'activity_key' = x->>'activity_key'
       where x->>'activity_key' not in ('memoria', 'situacao_negativa')
       union all
       select d.r
       from jsonb_array_elements(public.default_scoring_rules()) d(r)
       where d.r->>'activity_key' in ('final_feliz', 'fechar_festa', 'dar_pt', 'perder_coisa')
         and not exists (select 1 from jsonb_array_elements(g.scoring_rules) x where x->>'activity_key' = d.r->>'activity_key')
     ) s(r)
   )
 where g.scoring_rules @> '[{"activity_key":"memoria"}]'
    or g.scoring_rules @> '[{"activity_key":"situacao_negativa"}]'
    or not g.scoring_rules @> '[{"activity_key":"dar_pt"}]';

-- Farras ao vivo: ganham as novas atividades
insert into public.event_rules(event_id, activity_key, label, base_points, requires_confirmation, is_private, adults_only, is_custom, sort_order)
select e.id, d.r->>'activity_key', d.r->>'label', (d.r->>'base_points')::numeric,
       (d.r->>'requires_confirmation')::boolean, (d.r->>'is_private')::boolean, (d.r->>'adults_only')::boolean,
       false, (d.r->>'sort_order')::int
  from public.events e
  cross join jsonb_array_elements(public.default_scoring_rules()) d(r)
 where e.status = 'active'
   and d.r->>'activity_key' in ('final_feliz', 'fechar_festa', 'dar_pt', 'perder_coisa')
on conflict (event_id, activity_key) do nothing;

-- ... e perdem as duas antigas, se ninguém registrou nelas (registros antigos ficam guardados)
delete from public.event_rules er
 using public.events e
 where e.id = er.event_id and e.status = 'active'
   and er.activity_key in ('memoria', 'situacao_negativa') and er.label in ('Memória', 'Situação negativa')
   and not exists (select 1 from public.activities a where a.rule_id = er.id);

-- reordena os botões das farras ao vivo
update public.event_rules er
   set sort_order = (d.r->>'sort_order')::int
  from public.events e, jsonb_array_elements(public.default_scoring_rules()) d(r)
 where e.id = er.event_id and e.status = 'active' and not er.is_custom
   and d.r->>'activity_key' = er.activity_key;

-- >>>>> 20261214000012_kiss_points.sql
-- =====================================================================
-- FARRA — Migração 12: "Beijar alguém" passa a valer +30 (base 3 × 10)
-- Vale para farras novas, para os grupos que já existem e para as farras ao vivo.
-- Beijos já registrados continuam com os pontos que valiam na hora.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
create or replace function public.default_scoring_rules()
returns jsonb language sql immutable as $$
  select '[
    {"activity_key":"chegar","label":"Chegar em alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":1},
    {"activity_key":"fora","label":"Tomar um fora","base_points":-2,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":2},
    {"activity_key":"beijo","label":"Beijar alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":3},
    {"activity_key":"selinho","label":"Selinho","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":4},
    {"activity_key":"momento_especial","label":"Momento especial","base_points":10,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":5},
    {"activity_key":"final_feliz","label":"Final feliz","base_points":7,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":6},
    {"activity_key":"fechar_festa","label":"Fechar a festa","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":7},
    {"activity_key":"dar_pt","label":"Dar PT","base_points":-5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":8},
    {"activity_key":"perder_coisa","label":"Perder celular, chave ou carteira","base_points":-4,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":9},
    {"activity_key":"drink","label":"Drink","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":true,"sort_order":10},
    {"activity_key":"shot","label":"Shot","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":true,"sort_order":11},
    {"activity_key":"passar_mal","label":"Passar mal","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":false,"sort_order":12}
  ]'::jsonb
$$;

-- grupos que já existem (só se ainda estiver no valor antigo, para não desfazer ajuste do grupo)
update public.groups g
   set scoring_rules = (
     select jsonb_agg(case when x->>'activity_key' = 'beijo' and (x->>'base_points')::numeric = 5
                           then jsonb_set(x, '{base_points}', '3') else x end order by o)
     from jsonb_array_elements(g.scoring_rules) with ordinality t(x, o))
 where g.scoring_rules @> '[{"activity_key":"beijo","base_points":5}]';

-- farras ao vivo
update public.event_rules er
   set base_points = 3
  from public.events e
 where e.id = er.event_id and e.status = 'active'
   and er.activity_key = 'beijo' and er.base_points = 5;

-- >>>>> 20261215000013_location_share.sql
-- =====================================================================
-- FARRA — Migração 13: localização em tempo real no pedido de ajuda
-- Quem pede ajuda escolhe um amigo; só esse amigo vê a localização.
-- Atualiza enquanto o app de quem pediu estiver aberto. Para sozinho em
-- 2 horas ou quando a pessoa tocar em "Parar". Pode rodar quantas vezes quiser.
-- =====================================================================
create table if not exists public.location_shares (
  id          uuid primary key default gen_random_uuid(),
  event_id    uuid not null references public.events(id) on delete cascade,
  sharer_id   uuid not null references public.profiles(id) on delete cascade,
  viewer_id   uuid not null references public.profiles(id) on delete cascade,
  lat         double precision check (lat between -90 and 90),
  lng         double precision check (lng between -180 and 180),
  accuracy_m  real check (accuracy_m >= 0),
  located_at  timestamptz,
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null default now() + interval '2 hours',
  stopped_at  timestamptz,
  unique (event_id, sharer_id, viewer_id),
  check (sharer_id <> viewer_id)
);
create index if not exists location_shares_sharer_idx on public.location_shares(sharer_id) where stopped_at is null;
create index if not exists location_shares_viewer_idx on public.location_shares(viewer_id) where stopped_at is null;

alter table public.location_shares enable row level security;
drop policy if exists "localização: só quem compartilha e o amigo escolhido" on public.location_shares;
create policy "localização: só quem compartilha e o amigo escolhido" on public.location_shares
  for select to authenticated using (auth.uid() in (sharer_id, viewer_id));
-- sem insert/update/delete direto: só pelas funções abaixo
grant select on public.location_shares to authenticated;
revoke all on public.location_shares from anon;

-- Começa (ou recomeça) a compartilhar com um amigo que está na farra
create or replace function public.start_location_share(p_event_id uuid, p_viewer_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); v_id uuid;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if not exists (select 1 from event_participants where event_id = p_event_id and user_id = uid)
     or not exists (select 1 from event_participants where event_id = p_event_id and user_id = p_viewer_id)
     or p_viewer_id = uid then
    raise exception 'FARRA: escolha alguém que está na farra' using errcode = 'P0001';
  end if;
  insert into location_shares(event_id, sharer_id, viewer_id)
  values (p_event_id, uid, p_viewer_id)
  on conflict (event_id, sharer_id, viewer_id) do update
    set stopped_at = null, expires_at = now() + interval '2 hours', created_at = now()
  returning id into v_id;
  return v_id;
end $$;

-- Atualiza a posição em todos os compartilhamentos ativos de quem chamou
create or replace function public.update_my_location(p_lat double precision, p_lng double precision, p_accuracy real default null)
returns integer language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); n integer;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'FARRA: localização inválida' using errcode = 'P0001';
  end if;
  update location_shares
     set lat = p_lat, lng = p_lng, accuracy_m = greatest(coalesce(p_accuracy, 0), 0), located_at = now()
   where sharer_id = uid and stopped_at is null and expires_at > now();
  get diagnostics n = row_count;
  return n;
end $$;

-- Para de compartilhar (um amigo ou todos). Quem vê também pode encerrar.
create or replace function public.stop_location_share(p_share_id uuid default null)
returns integer language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); n integer;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  update location_shares set stopped_at = now()
   where stopped_at is null
     and (case when p_share_id is null then sharer_id = uid
               else id = p_share_id and uid in (sharer_id, viewer_id) end);
  get diagnostics n = row_count;
  return n;
end $$;

revoke execute on function public.start_location_share(uuid, uuid) from anon, public;
revoke execute on function public.update_my_location(double precision, double precision, real) from anon, public;
revoke execute on function public.stop_location_share(uuid) from anon, public;
grant execute on function public.start_location_share(uuid, uuid) to authenticated;
grant execute on function public.update_my_location(double precision, double precision, real) to authenticated;
grant execute on function public.stop_location_share(uuid) to authenticated;

-- O aviso de ajuda leva direto para o mapa quando há localização sendo compartilhada
create or replace function public.ask_for_help(p_event_id uuid, p_friend_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); v_share uuid;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if not exists (select 1 from event_participants where event_id = p_event_id and user_id = uid)
     or not exists (select 1 from event_participants where event_id = p_event_id and user_id = p_friend_id)
     or p_friend_id = uid then
    raise exception 'FARRA: escolha alguém que está na farra' using errcode = 'P0001';
  end if;
  select id into v_share from location_shares
   where event_id = p_event_id and sharer_id = uid and viewer_id = p_friend_id
     and stopped_at is null and expires_at > now();
  if exists (select 1 from notifications where user_id = p_friend_id and type = 'help.requested'
             and payload->>'from' = uid::text and created_at > now() - interval '1 minute'
             and (v_share is null or payload->>'share_id' = v_share::text)) then
    return; -- já avisado agora há pouco
  end if;
  -- ignora preferências: pedido de ajuda sempre chega
  insert into notifications(user_id, type, payload)
  values (p_friend_id, 'help.requested', jsonb_build_object('event_id', p_event_id, 'from', uid,
          'from_name', (select coalesce(nullif(first_name, ''), username) from profiles where id = uid))
          || case when v_share is null then '{}'::jsonb else jsonb_build_object('share_id', v_share) end);
end $$;
revoke execute on function public.ask_for_help(uuid, uuid) from anon, public;
grant execute on function public.ask_for_help(uuid, uuid) to authenticated;

-- tempo real para o mapa do amigo
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime'
                     and schemaname = 'public' and tablename = 'location_shares') then
    alter publication supabase_realtime add table public.location_shares;
  end if;
end $$;

-- >>>>> 20261215000014_videos.sql
-- =====================================================================
-- FARRA — Migração 14: vídeos curtos no álbum da farra
-- Até 15 segundos e 30 MB por vídeo, no máximo 20 vídeos por pessoa em cada farra
-- (o plano grátis do Supabase tem 1 GB de armazenamento no total).
-- Pode rodar quantas vezes quiser.
-- =====================================================================
alter table public.photos add column if not exists media_type text not null default 'image';
alter table public.photos add column if not exists poster_path text;
alter table public.photos add column if not exists duration_s numeric(5,2);
alter table public.photos drop constraint if exists photos_media_type_check;
alter table public.photos add constraint photos_media_type_check check (media_type in ('image', 'video'));
alter table public.photos drop constraint if exists photos_video_check;
alter table public.photos add constraint photos_video_check
  check (media_type = 'image' or (duration_s is not null and duration_s > 0 and duration_s <= 15.5));

create or replace function public.photos_media_guard()
returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' then
    new.media_type := old.media_type;
    new.poster_path := old.poster_path;
    new.duration_s := old.duration_s;
    return new;
  end if;
  if new.poster_path is not null
     and (split_part(new.poster_path, '/', 1) <> new.event_id::text
          or split_part(new.poster_path, '/', 2) <> new.uploader_id::text) then
    raise exception 'FARRA: caminho de capa inválido' using errcode = 'P0001';
  end if;
  if new.media_type = 'video'
     and (select count(*) from photos where event_id = new.event_id and uploader_id = new.uploader_id and media_type = 'video') >= 20 then
    raise exception 'FARRA: limite de 20 vídeos por pessoa nesta farra' using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists photos_media_guard on public.photos;
create trigger photos_media_guard before insert or update on public.photos
  for each row execute function public.photos_media_guard();

-- o armazenamento das farras passa a aceitar vídeo (até 30 MB por arquivo)
update storage.buckets
   set file_size_limit = 31457280,
       allowed_mime_types = array['image/jpeg','image/png','image/webp','image/heic','video/mp4','video/quicktime','video/webm']
 where id = 'event-photos';

-- >>>>> 20261215000015_push.sql
-- =====================================================================
-- FARRA — Migração 15: notificações no celular (push)
-- Cada aviso novo (tabela notifications) também vira uma notificação no
-- celular de quem ativou. O banco chama o servidor do app (Vercel), que envia.
-- Pode rodar quantas vezes quiser. No final aparece a SENHA DO PUSH:
-- copie e cole na Vercel como PUSH_SECRET (veja o LEIAME).
-- =====================================================================
do $$
begin
  create extension if not exists pg_net;
exception when others then
  raise notice 'pg_net indisponível (%): as notificações no celular ficam desligadas', sqlerrm;
end $$;

-- Celulares/navegadores que ativaram as notificações
create table if not exists public.push_subscriptions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  endpoint    text not null unique check (endpoint like 'https://%'),
  p256dh      text not null,
  auth        text not null,
  user_agent  text,
  created_at  timestamptz not null default now()
);
create index if not exists push_subscriptions_user_idx on public.push_subscriptions(user_id);
alter table public.push_subscriptions enable row level security;
drop policy if exists "push: ver as minhas" on public.push_subscriptions;
drop policy if exists "push: cadastrar as minhas" on public.push_subscriptions;
drop policy if exists "push: apagar as minhas" on public.push_subscriptions;
create policy "push: ver as minhas" on public.push_subscriptions for select to authenticated using (user_id = auth.uid());
create policy "push: cadastrar as minhas" on public.push_subscriptions for insert to authenticated with check (user_id = auth.uid());
create policy "push: apagar as minhas" on public.push_subscriptions for delete to authenticated using (user_id = auth.uid());
grant select, insert, delete on public.push_subscriptions to authenticated;
revoke all on public.push_subscriptions from anon;

-- Configuração interna: endereço do servidor e senha compartilhada. Ninguém do app lê.
create table if not exists public.push_config (
  id      int primary key default 1 check (id = 1),
  url     text not null,
  secret  text not null
);
alter table public.push_config enable row level security; -- sem políticas = ninguém do app acessa
revoke all on public.push_config from anon, authenticated;
insert into public.push_config(id, url, secret)
values (1, 'https://farra-omega.vercel.app/api/push', encode(gen_random_bytes(24), 'hex'))
on conflict (id) do nothing;

-- A cada aviso novo, pede ao servidor para mandar o push (não trava nada se falhar)
create or replace function public.notifications_push()
returns trigger language plpgsql security definer set search_path = public as $$
declare cfg push_config; subs jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('endpoint', s.endpoint, 'keys', jsonb_build_object('p256dh', s.p256dh, 'auth', s.auth))), '[]'::jsonb)
    into subs from push_subscriptions s where s.user_id = new.user_id;
  if subs = '[]'::jsonb then return new; end if;
  select * into cfg from push_config where id = 1;
  if not found then return new; end if;
  perform net.http_post(
    url := cfg.url,
    body := jsonb_build_object('secret', cfg.secret,
              'notification', jsonb_build_object('id', new.id, 'type', new.type, 'payload', new.payload),
              'subscriptions', subs),
    headers := '{"Content-Type": "application/json"}'::jsonb,
    timeout_milliseconds := 5000);
  return new;
exception when others then
  return new; -- push é extra: o aviso dentro do app continua funcionando
end $$;
revoke execute on function public.notifications_push() from anon, public;
drop trigger if exists notifications_push on public.notifications;
create trigger notifications_push after insert on public.notifications
  for each row execute function public.notifications_push();

-- O servidor avisa quais celulares não existem mais (desinstalou, trocou de aparelho)
create or replace function public.remove_dead_push_subscriptions(p_secret text, p_endpoints text[])
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if p_secret is null or p_secret <> (select secret from push_config where id = 1) then
    raise exception 'FARRA: não autorizado' using errcode = '42501';
  end if;
  delete from push_subscriptions where endpoint = any(p_endpoints);
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.remove_dead_push_subscriptions(text, text[]) from public, authenticated;
grant execute on function public.remove_dead_push_subscriptions(text, text[]) to anon;

-- Mostra a senha para colar na Vercel (PUSH_SECRET)
select secret as "PUSH_SECRET (copie e cole na Vercel)" from public.push_config where id = 1;

-- >>>>> 20261215000016_surprises.sql
-- =====================================================================
-- FARRA — Migração 16: Shot e Bebida valendo ponto, desafios surpresa,
-- ponto em dobro e a regra "1 confirma, 2 negam" no app todo.
-- Pode rodar quantas vezes quiser.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Shot (+15) e Bebida (+5): deixam de ser privados e passam a pontuar
-- ---------------------------------------------------------------------
create or replace function public.default_scoring_rules()
returns jsonb language sql immutable as $$
  select '[
    {"activity_key":"chegar","label":"Chegar em alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":1},
    {"activity_key":"fora","label":"Tomar um fora","base_points":-2,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":2},
    {"activity_key":"beijo","label":"Beijar alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":3},
    {"activity_key":"selinho","label":"Selinho","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":4},
    {"activity_key":"momento_especial","label":"Beijar nave","base_points":6,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":5},
    {"activity_key":"final_feliz","label":"Final feliz","base_points":7,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":6},
    {"activity_key":"fechar_festa","label":"Fechar a festa","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":7},
    {"activity_key":"dar_pt","label":"Dar PT","base_points":-5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":8},
    {"activity_key":"perder_coisa","label":"Perder celular, chave ou carteira","base_points":-4,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":9},
    {"activity_key":"drink","label":"Bebida","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":true,"sort_order":10},
    {"activity_key":"shot","label":"Shot","base_points":1.5,"requires_confirmation":false,"is_private":false,"adults_only":true,"sort_order":11},
    {"activity_key":"passar_mal","label":"Passar mal","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":false,"sort_order":12},
    {"activity_key":"ficar_casal","label":"Ficar de casal","base_points":-3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":13}
  ]'::jsonb
$$;

-- grupos que já existem (só mexe se ainda estiver como antes: privado e valendo 0)
update public.groups g
   set scoring_rules = (
     select jsonb_agg(case
              when x->>'activity_key' = 'drink' and coalesce((x->>'base_points')::numeric, 0) = 0
                then x || '{"label":"Bebida","base_points":0.5,"is_private":false,"adults_only":true}'::jsonb
              when x->>'activity_key' = 'shot' and coalesce((x->>'base_points')::numeric, 0) = 0
                then x || '{"base_points":1.5,"is_private":false,"adults_only":true}'::jsonb
              else x end order by o)
     from jsonb_array_elements(g.scoring_rules) with ordinality t(x, o))
 where g.scoring_rules @> '[{"activity_key":"drink","base_points":0}]'
    or g.scoring_rules @> '[{"activity_key":"shot","base_points":0}]';

-- farras ao vivo
update public.event_rules er
   set label = case er.activity_key when 'drink' then 'Bebida' else er.label end,
       base_points = case er.activity_key when 'drink' then 0.5 else 1.5 end,
       is_private = false, adults_only = true
  from public.events e
 where e.id = er.event_id and e.status = 'active'
   and er.activity_key in ('drink', 'shot') and er.base_points = 0;

-- ---------------------------------------------------------------------
-- 2. Catálogo de desafios surpresa (pontos em base: o grupo multiplica por 10)
-- ---------------------------------------------------------------------
create or replace function public.surprise_catalog()
returns jsonb language sql immutable as $$
  select '[
    {"key":"desconhecido","label":"Desafio: foto com desconhecido","title":"Tirar foto com um desconhecido","base_points":1.5,"minutes":20,"everyone":false},
    {"key":"grupo","label":"Desafio: foto do grupo inteiro","title":"Foto do grupo inteiro junto","base_points":2,"minutes":20,"everyone":true},
    {"key":"drink_gratis","label":"Desafio: drink de graça","title":"Conseguir um drink de graça","base_points":2,"minutes":20,"everyone":false},
    {"key":"rodada","label":"Desafio: pagar uma rodada","title":"Pagar uma rodada para alguém do grupo","base_points":4,"minutes":20,"everyone":false},
    {"key":"primeira_foto","label":"Desafio: 1ª foto no álbum","title":"Primeiro a postar foto no álbum em 5 minutos","base_points":0.5,"minutes":5,"everyone":false},
    {"key":"seguranca","label":"Desafio: foto com o segurança","title":"Tirar foto com o segurança","base_points":2,"minutes":20,"everyone":false},
    {"key":"forasteiro","label":"Desafio: alguém de fora","title":"Foto com alguém de outra cidade ou país","base_points":2,"minutes":20,"everyone":false},
    {"key":"beijo","label":"Desafio: beijar alguém","title":"Beijar alguém antes do fim do desafio","base_points":4,"minutes":20,"everyone":false},
    {"key":"cupido","label":"Desafio: cupido","title":"Fazer um amigo ficar com alguém, você de cupido","base_points":3.5,"minutes":20,"everyone":false},
    {"key":"grito","label":"Desafio: grito de FARRA","title":"Fazer um desconhecido gritar \"FARRA!\" num vídeo","base_points":2,"minutes":20,"everyone":false}
  ]'::jsonb
$$;

-- ---------------------------------------------------------------------
-- 3. Tabela dos desafios/pontos em dobro de cada farra
-- ---------------------------------------------------------------------
create table if not exists public.event_surprises (
  id            uuid primary key default gen_random_uuid(),
  event_id      uuid not null references public.events(id) on delete cascade,
  kind          text not null check (kind in ('challenge', 'double')),
  origin        text not null default 'random' check (origin in ('random', 'quiet')),
  challenge_key text,
  title         text not null default '',
  rule_id       uuid references public.event_rules(id) on delete set null,
  everyone      boolean not null default false,
  duration_s    int not null check (duration_s between 60 and 3600),
  planned_at    timestamptz not null,
  started_at    timestamptz,
  deadline      timestamptz,          -- quando acaba (nulo enquanto pausado)
  remaining_s   numeric(8,1),         -- tempo que falta (guardado na pausa)
  status        text not null default 'scheduled'
                check (status in ('scheduled', 'active', 'paused', 'won', 'expired', 'skipped')),
  winner_id     uuid references public.profiles(id) on delete set null,
  created_at    timestamptz not null default now()
);
create index if not exists event_surprises_event_idx on public.event_surprises(event_id, status);

alter table public.activities add column if not exists bonus_multiplier numeric(4,2) not null default 1;
alter table public.activities add column if not exists surprise_id uuid;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'activities_surprise_id_fkey') then
    alter table public.activities add constraint activities_surprise_id_fkey
      foreign key (surprise_id) references public.event_surprises(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'activities_bonus_multiplier_check') then
    alter table public.activities add constraint activities_bonus_multiplier_check
      check (bonus_multiplier between 1 and 5);
  end if;
end $$;
create index if not exists activities_surprise_idx on public.activities(surprise_id) where surprise_id is not null;

alter table public.event_surprises enable row level security;
drop policy if exists "surpresas: membros veem as que já começaram" on public.event_surprises;
create policy "surpresas: membros veem as que já começaram" on public.event_surprises
  for select to authenticated
  using (status not in ('scheduled', 'skipped') and public.can_view_event(event_id));
-- sem políticas de escrita: só as funções abaixo mexem
grant select on public.event_surprises to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime'
                     and schemaname = 'public' and tablename = 'event_surprises') then
    alter publication supabase_realtime add table public.event_surprises;
  end if;
end $$;

-- membros não podem criar atividades com nome de desafio
create or replace function public.event_rules_before_insert()
returns trigger language plpgsql as $$
begin
  if current_user = 'authenticated' then
    if new.activity_key like 'desafio\_%' then
      raise exception 'FARRA: esse nome é reservado para os desafios surpresa' using errcode = 'P0001';
    end if;
    if not public.is_group_admin((select group_id from events where id = new.event_id)) then
      new.is_custom := true;
      new.requires_confirmation := true;   -- personalizadas criadas por membros precisam de confirmação
      if abs(new.base_points) > 10 then
        raise exception 'FARRA: pontuação personalizada deve ficar entre -10 e +10' using errcode = 'P0001';
      end if;
    end if;
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------------
-- 4. Pontos: uma função só calcula o que cada pessoa deve ter por um registro
--    (vale para dobro e para desafio que dá ponto para todo mundo)
-- ---------------------------------------------------------------------
create or replace function public.settle_activity(p_act uuid, p_valid boolean, p_by uuid, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare act activities; ev events; rule event_rules; per numeric; t record; net numeric; want numeric;
begin
  select * into act from activities where id = p_act;
  select * into ev from events where id = act.event_id;
  select * into rule from event_rules where id = act.rule_id;
  per := rule.base_points * ev.score_multiplier * act.bonus_multiplier;
  for t in
    select act.user_id as user_id
    union
    select ep.user_id from event_participants ep
      join event_surprises s on s.id = act.surprise_id and s.everyone
     where ep.event_id = act.event_id
    union
    select st.user_id from score_transactions st where st.activity_id = act.id
  loop
    select coalesce(sum(points), 0) into net from score_transactions
     where activity_id = act.id and user_id = t.user_id;
    want := case when p_valid then per else 0 end;
    if want - net <> 0 then
      insert into score_transactions(user_id, group_id, event_id, activity_id, points, reason, created_by)
      values (t.user_id, ev.group_id, ev.id, act.id, want - net, p_reason, p_by);
    end if;
  end loop;
end $$;

-- Quantas negações derrubam um registro: 2, ou 1 se só houver mais uma pessoa na farra
create or replace function public.rejections_needed(p_event uuid, p_author uuid)
returns int language sql stable security definer set search_path = public as $$
  select case when count(*) <= 1 then 1 else 2 end
    from event_participants where event_id = p_event and user_id <> p_author
$$;

-- ---------------------------------------------------------------------
-- 5. Relógio dos desafios: pausa enquanto alguém espera confirmação
-- ---------------------------------------------------------------------
create or replace function public.surprise_sync(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare s event_surprises; ev events; pend boolean;
begin
  select * into s from event_surprises where id = p_id for update;
  if not found or s.status not in ('active', 'paused') then return; end if;
  select * into ev from events where id = s.event_id;
  pend := exists (select 1 from activities where surprise_id = s.id and status = 'pending');

  if s.status = 'active' and pend then
    update event_surprises
       set status = 'paused', remaining_s = greatest(0, extract(epoch from s.deadline - now())), deadline = null
     where id = s.id;
  elsif s.status = 'paused' and not pend then
    if ev.status <> 'active' or (ev.ends_at is not null and ev.ends_at <= now()) or coalesce(s.remaining_s, 0) <= 0 then
      update event_surprises set status = 'expired', deadline = null where id = s.id;
    else
      update event_surprises
         set status = 'active', deadline = now() + make_interval(secs => s.remaining_s::double precision), remaining_s = null
       where id = s.id;
    end if;
  elsif s.status = 'active' and s.deadline <= now() then
    update event_surprises set status = 'expired' where id = s.id;
  end if;
end $$;

-- Depois de confirmar/negar/desfazer um registro ligado a um desafio ou dobro
create or replace function public.surprise_after_decision(p_act uuid)
returns void language plpgsql security definer set search_path = public as $$
declare act activities; s event_surprises; m record; who text;
begin
  select * into act from activities where id = p_act;
  if act.surprise_id is null then return; end if;
  select * into s from event_surprises where id = act.surprise_id for update;
  if not found then return; end if;

  if s.kind = 'challenge' and act.status = 'confirmed' and s.status <> 'won' then
    update event_surprises set status = 'won', winner_id = act.user_id, deadline = null, remaining_s = null
     where id = s.id;
    -- quem também tinha marcado fica sem: o desafio acaba no primeiro confirmado
    update activities set status = 'cancelled'
     where surprise_id = s.id and status = 'pending' and id <> act.id;
    select coalesce(nullif(first_name, ''), username) into who from profiles where id = act.user_id;
    for m in select user_id from event_participants where event_id = s.event_id loop
      perform public.notify(m.user_id, 'surprise.won',
        jsonb_build_object('event_id', s.event_id, 'surprise_id', s.id, 'title', s.title,
                           'winner_name', who, 'everyone', s.everyone));
    end loop;
    return;
  end if;
  perform public.surprise_sync(s.id);
end $$;

-- ---------------------------------------------------------------------
-- 6. Registrar atividade (agora com ponto em dobro)
-- ---------------------------------------------------------------------
create or replace function public.log_activity(
  p_event_id uuid, p_activity_key text, p_client_id uuid, p_note text default null)
returns public.activities language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  ev events;
  rule event_rules;
  act activities;
  dbl event_surprises;
  v_status activity_status;
  v_label text;
  m record;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if p_client_id is null then raise exception 'FARRA: client_id obrigatório'; end if;

  select * into act from activities where client_id = p_client_id;
  if found then
    if act.user_id <> uid then raise exception 'FARRA: registro inválido'; end if;
    return act; -- já registrado (reenvio após reconexão)
  end if;

  select * into ev from events where id = p_event_id;
  if not found then raise exception 'FARRA: farra não encontrada' using errcode = 'P0001'; end if;
  if ev.status <> 'active' then raise exception 'FARRA: esta farra já foi encerrada' using errcode = 'P0001'; end if;
  if not exists (select 1 from event_participants where event_id = ev.id and user_id = uid) then
    raise exception 'FARRA: você não está nesta farra' using errcode = 'P0001';
  end if;

  if p_activity_key like 'desafio\_%' then
    raise exception 'FARRA: desafio surpresa se marca no card do desafio' using errcode = 'P0001';
  end if;
  select * into rule from event_rules where event_id = ev.id and activity_key = p_activity_key;
  if not found then raise exception 'FARRA: atividade desconhecida' using errcode = 'P0001'; end if;

  if rule.adults_only and not exists (select 1 from profiles where id = uid and public.is_adult(birth_date)) then
    raise exception 'FARRA: disponível apenas para maiores de 18 anos' using errcode = 'P0001';
  end if;

  -- proteção contra toques repetidos / spam
  if exists (select 1 from activities where user_id = uid and rule_id = rule.id
             and created_at > now() - interval '3 seconds') then
    raise exception 'FARRA: calma! Você acabou de registrar isso' using errcode = 'P0001';
  end if;
  if (select count(*) from activities where user_id = uid and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'FARRA: muitos registros em pouco tempo' using errcode = 'P0001';
  end if;

  -- ponto em dobro valendo para esta atividade? (pausado também vale: o tempo só está parado)
  select * into dbl from event_surprises
   where event_id = ev.id and kind = 'double' and rule_id = rule.id
     and (status = 'paused' or (status = 'active' and deadline > now()))
   limit 1 for update;

  v_status := case when rule.requires_confirmation or dbl.id is not null then 'pending' else 'valid' end;

  insert into activities(event_id, user_id, rule_id, note, client_id, status, is_private, bonus_multiplier, surprise_id)
  values (ev.id, uid, rule.id, left(p_note, 280), p_client_id, v_status, rule.is_private,
          case when dbl.id is not null then 2 else 1 end, dbl.id)
  returning * into act;

  if v_status = 'valid' and rule.base_points <> 0 then
    perform public.settle_activity(act.id, true, uid, 'activity');
  end if;

  if v_status = 'pending' then
    v_label := rule.label || case when dbl.id is not null then ' (em dobro)' else '' end;
    for m in select user_id from event_participants where event_id = ev.id and user_id <> uid loop
      perform public.notify(m.user_id, 'confirmation.requested',
        jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', v_label));
    end loop;
  end if;

  if dbl.id is not null then perform public.surprise_sync(dbl.id); end if;
  return act;
end $$;

-- ---------------------------------------------------------------------
-- 7. "Cumpri o desafio"
-- ---------------------------------------------------------------------
create or replace function public.claim_surprise(p_surprise_id uuid, p_client_id uuid, p_note text default null)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); s event_surprises; ev events; act activities; m record;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if p_client_id is null then raise exception 'FARRA: client_id obrigatório'; end if;
  select * into act from activities where client_id = p_client_id;
  if found then
    if act.user_id <> uid then raise exception 'FARRA: registro inválido'; end if;
    return act;
  end if;

  select * into s from event_surprises where id = p_surprise_id for update;
  if not found or s.status in ('scheduled', 'skipped') then
    raise exception 'FARRA: desafio não encontrado' using errcode = 'P0001';
  end if;
  select * into ev from events where id = s.event_id;
  if not exists (select 1 from event_participants where event_id = ev.id and user_id = uid) then
    raise exception 'FARRA: você não está nesta farra' using errcode = 'P0001';
  end if;
  if s.kind <> 'challenge' then
    raise exception 'FARRA: no ponto em dobro é só registrar a atividade normalmente' using errcode = 'P0001';
  end if;
  if s.status = 'won' then raise exception 'FARRA: alguém já completou este desafio' using errcode = 'P0001'; end if;
  if s.status = 'expired' or (s.status = 'active' and s.deadline <= now()) then
    raise exception 'FARRA: o tempo deste desafio acabou' using errcode = 'P0001';
  end if;
  if exists (select 1 from activities where surprise_id = s.id and user_id = uid and status = 'pending') then
    raise exception 'FARRA: você já marcou. Agora é esperar um amigo confirmar' using errcode = 'P0001';
  end if;

  insert into activities(event_id, user_id, rule_id, note, client_id, status, is_private, bonus_multiplier, surprise_id)
  values (ev.id, uid, s.rule_id, left(p_note, 280), p_client_id, 'pending', false, 1, s.id)
  returning * into act;

  for m in select user_id from event_participants where event_id = ev.id and user_id <> uid loop
    perform public.notify(m.user_id, 'confirmation.requested',
      jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', s.title));
  end loop;
  perform public.surprise_sync(s.id);
  return act;
end $$;

-- ---------------------------------------------------------------------
-- 8. Confirmar / negar: 1 confirmação basta, negação precisa de 2
--    (ou 1, se só houver mais uma pessoa na farra). Vale para tudo no app.
-- ---------------------------------------------------------------------
create or replace function public.confirm_activity(p_activity_id uuid, p_decision public.confirmation_decision)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); act activities; ev events; rule event_rules; neg int; v_final activity_status;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  select * into act from activities where id = p_activity_id for update;
  if not found then raise exception 'FARRA: registro não encontrado' using errcode = 'P0001'; end if;
  if act.user_id = uid then
    raise exception 'FARRA: você não pode confirmar a própria atividade' using errcode = 'P0001';
  end if;
  if not exists (select 1 from event_participants where event_id = act.event_id and user_id = uid) then
    raise exception 'FARRA: só quem está na farra pode confirmar' using errcode = 'P0001';
  end if;
  if act.status <> 'pending' then
    raise exception 'FARRA: esta atividade não está aguardando confirmação' using errcode = 'P0001';
  end if;
  if exists (select 1 from activity_confirmations where activity_id = act.id and confirmer_id = uid) then
    raise exception 'FARRA: você já respondeu este registro' using errcode = 'P0001';
  end if;

  select * into ev from events where id = act.event_id;
  select * into rule from event_rules where id = act.rule_id;

  insert into activity_confirmations(activity_id, confirmer_id, decision) values (act.id, uid, p_decision);

  if p_decision = 'confirmed' then
    update activities set status = 'confirmed' where id = act.id returning * into act;
    perform public.settle_activity(act.id, true, uid, 'confirmation');
    perform public.notify(act.user_id, 'confirmation.confirmed',
      jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', rule.label));
  else
    select count(*) into neg from activity_confirmations
     where activity_id = act.id and decision in ('rejected', 'disputed');
    if neg >= public.rejections_needed(act.event_id, act.user_id) then
      v_final := case when exists (select 1 from activity_confirmations where activity_id = act.id and decision = 'disputed')
                    then 'disputed' else 'rejected' end;
      update activities set status = v_final where id = act.id returning * into act;
      perform public.notify(act.user_id, 'confirmation.' || v_final::text,
        jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', rule.label));
    else
      perform public.notify(act.user_id, 'confirmation.rejected_once',
        jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', rule.label));
    end if;
  end if;

  perform public.surprise_after_decision(act.id);
  select * into act from activities where id = act.id;
  return act;
end $$;

-- Desfaz um registro: o autor (com a farra ativa) ou um administrador do grupo.
create or replace function public.undo_activity(p_activity_id uuid)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); act activities; ev events; net numeric; is_admin boolean;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  select * into act from activities where id = p_activity_id for update;
  if not found then raise exception 'FARRA: registro não encontrado' using errcode = 'P0001'; end if;
  select * into ev from events where id = act.event_id;
  is_admin := exists (select 1 from group_members where group_id = ev.group_id and user_id = uid and role in ('owner','admin'));

  if not (is_admin or (act.user_id = uid and ev.status = 'active')) then
    raise exception 'FARRA: você não pode desfazer este registro' using errcode = 'P0001';
  end if;
  if act.status in ('cancelled', 'rejected') then return act; end if;

  select coalesce(sum(points), 0) into net from score_transactions where activity_id = act.id;
  perform public.settle_activity(act.id, false, uid, case when act.user_id = uid then 'undo' else 'admin_correction' end);
  update activities set status = 'cancelled' where id = act.id returning * into act;

  if act.user_id <> uid then
    insert into audit_logs(actor_id, group_id, event_id, action, details)
    values (uid, ev.group_id, ev.id, 'activity.cancelled_by_admin',
            jsonb_build_object('activity_id', act.id, 'user_id', act.user_id, 'points_reverted', net));
  end if;
  perform public.surprise_after_decision(act.id);
  return act;
end $$;

-- Administrador resolve contestação: valida (pontua) ou rejeita
create or replace function public.resolve_activity(p_activity_id uuid, p_accept boolean)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); act activities; ev events;
begin
  select * into act from activities where id = p_activity_id for update;
  if not found then raise exception 'FARRA: registro não encontrado' using errcode = 'P0001'; end if;
  select * into ev from events where id = act.event_id;
  if not exists (select 1 from group_members where group_id = ev.group_id and user_id = uid and role in ('owner','admin')) then
    raise exception 'FARRA: apenas administradores' using errcode = 'P0001';
  end if;
  if act.status not in ('pending', 'disputed') then
    raise exception 'FARRA: nada para resolver aqui' using errcode = 'P0001';
  end if;

  perform public.settle_activity(act.id, p_accept, uid, 'admin_correction');
  update activities set status = case when p_accept then 'confirmed' else 'rejected' end::activity_status
   where id = act.id returning * into act;
  insert into audit_logs(actor_id, group_id, event_id, action, details)
  values (uid, ev.group_id, ev.id, 'activity.dispute_resolved',
          jsonb_build_object('activity_id', act.id, 'accepted', p_accept));
  perform public.notify(act.user_id, 'confirmation.resolved',
    jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'accepted', p_accept));
  perform public.surprise_after_decision(act.id);
  return act;
end $$;

-- Administrador corrige o valor de uma regra numa farra: recalcula tudo (dobro e "todo mundo" incluídos)
create or replace function public.admin_update_event_rule(p_rule_id uuid, p_base_points numeric)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); rule event_rules; ev events; a record;
begin
  select * into rule from event_rules where id = p_rule_id for update;
  if not found then raise exception 'FARRA: regra não encontrada' using errcode = 'P0001'; end if;
  select * into ev from events where id = rule.event_id;
  if not exists (select 1 from group_members where group_id = ev.group_id and user_id = uid and role in ('owner','admin')) then
    raise exception 'FARRA: apenas administradores' using errcode = 'P0001';
  end if;
  update event_rules set base_points = p_base_points where id = rule.id;
  for a in select id from activities where rule_id = rule.id and status in ('valid','confirmed') loop
    perform public.settle_activity(a.id, true, uid, 'admin_correction');
  end loop;
  insert into audit_logs(actor_id, group_id, event_id, action, details)
  values (uid, ev.group_id, ev.id, 'rule.points_changed',
          jsonb_build_object('rule_id', rule.id, 'activity_key', rule.activity_key,
                             'old', rule.base_points, 'new', p_base_points));
end $$;

-- ---------------------------------------------------------------------
-- 9. Sorteio e relógio das surpresas
-- ---------------------------------------------------------------------
-- Só farras com mais de 1h30 entram
create or replace function public.surprise_eligible(p_event uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from events where id = p_event and status = 'active' and ends_at is not null
                 and ends_at - starts_at > interval '90 minutes')
$$;

-- Sorteia 2 desafios (os menos usados no grupo) e 1 ponto em dobro em momentos diferentes
create or replace function public.schedule_surprises(p_event uuid)
returns void language plpgsql security definer set search_path = public as $$
declare ev events; w_start timestamptz; w_end timestamptz; half interval; t1 timestamptz; t2 timestamptz;
        times timestamptz[] := '{}'; c jsonb; i int := 0; td timestamptz; ok boolean; tries int;
begin
  if not public.surprise_eligible(p_event) then return; end if;
  if exists (select 1 from event_surprises where event_id = p_event and origin = 'random' and status <> 'skipped') then
    return;
  end if;
  select * into ev from events where id = p_event;
  w_start := greatest(now(), ev.starts_at + interval '15 minutes');
  w_end := ev.ends_at - interval '25 minutes';
  if w_end <= w_start then return; end if;
  half := (w_end - w_start) / 2;
  t1 := w_start + random() * half;
  t2 := w_start + half + random() * half;
  if t2 < t1 + interval '25 minutes' then t2 := t1 + interval '25 minutes'; end if;

  for c in
    select x from jsonb_array_elements(public.surprise_catalog()) x
      left join (select es.challenge_key, max(es.created_at) as last_used
                   from event_surprises es join events e on e.id = es.event_id
                  where e.group_id = ev.group_id and es.kind = 'challenge' and es.status <> 'skipped'
                  group by es.challenge_key) u on u.challenge_key = x->>'key'
     order by u.last_used nulls first, random()
     limit 2
  loop
    i := i + 1;
    if i = 2 and t2 > w_end then exit; end if;
    insert into event_surprises(event_id, kind, challenge_key, title, everyone, duration_s, planned_at)
    values (p_event, 'challenge', c->>'key', c->>'title', (c->>'everyone')::boolean,
            (c->>'minutes')::int * 60, case i when 1 then t1 else t2 end);
    times := times || case i when 1 then t1 else t2 end;
  end loop;

  -- ponto em dobro aleatório, longe dos desafios
  for tries in 1..40 loop
    td := w_start + random() * (ev.ends_at - interval '12 minutes' - w_start);
    ok := not exists (select 1 from unnest(times) t
                       where td > t - interval '12 minutes' and td < t + interval '22 minutes');
    if ok then
      insert into event_surprises(event_id, kind, duration_s, planned_at) values (p_event, 'double', 600, td);
      exit;
    end if;
  end loop;
end $$;

-- Liga uma surpresa: cria a atividade do desafio ou escolhe a atividade em dobro, e avisa a galera
create or replace function public.activate_surprise(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare s event_surprises; ev events; c jsonb; r event_rules; m record; pts numeric;
begin
  select * into s from event_surprises where id = p_id for update;
  select * into ev from events where id = s.event_id;
  if s.kind = 'challenge' then
    select x into c from jsonb_array_elements(public.surprise_catalog()) x where x->>'key' = s.challenge_key;
    if c is null then update event_surprises set status = 'skipped' where id = s.id; return; end if;
    insert into event_rules(event_id, activity_key, label, base_points, requires_confirmation, sort_order)
    values (ev.id, 'desafio_' || s.challenge_key, c->>'label', (c->>'base_points')::numeric, true, 900)
    on conflict (event_id, activity_key) do update set requires_confirmation = true
    returning * into r;
    pts := r.base_points * ev.score_multiplier;
  else
    select * into r from event_rules
     where event_id = ev.id and not is_private and not adults_only and base_points > 0
       and activity_key not like 'desafio\_%'
     order by random() limit 1;
    if not found then update event_surprises set status = 'skipped' where id = s.id; return; end if;
    pts := r.base_points * ev.score_multiplier * 2;
  end if;

  update event_surprises
     set status = 'active', rule_id = r.id, title = case when s.kind = 'double' then r.label else s.title end,
         started_at = now(), deadline = now() + make_interval(secs => s.duration_s)
   where id = s.id returning * into s;

  for m in select user_id from event_participants where event_id = ev.id loop
    perform public.notify(m.user_id, case s.kind when 'challenge' then 'surprise.started' else 'double.started' end,
      jsonb_build_object('event_id', ev.id, 'surprise_id', s.id, 'title', s.title,
                         'points', pts, 'minutes', s.duration_s / 60, 'everyone', s.everyone));
  end loop;
end $$;

-- Roda a cada minuto (pg_cron) e também quando alguém está com a farra aberta
create or replace function public.run_surprises(p_event_id uuid default null)
returns integer language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); ev events; s event_surprises; last_at timestamptz; n int := 0; min_left interval;
begin
  for ev in
    select * from events e
     where e.status = 'active'
       and (p_event_id is null or e.id = p_event_id)
       and (uid is null or exists (select 1 from event_participants p where p.event_id = e.id and p.user_id = uid))
  loop
    perform pg_advisory_xact_lock(hashtext('farra-surpresa-' || ev.id::text));

    -- acabou o tempo
    update event_surprises set status = 'expired', deadline = null
     where event_id = ev.id and status = 'active' and deadline <= now();

    if (ev.ends_at is not null and ev.ends_at <= now()) or not public.surprise_eligible(ev.id) then
      update event_surprises set status = 'skipped' where event_id = ev.id and status = 'scheduled';
      continue;
    end if;

    perform public.schedule_surprises(ev.id);

    if not exists (select 1 from event_surprises where event_id = ev.id and status in ('active', 'paused')) then
      select * into s from event_surprises
       where event_id = ev.id and status = 'scheduled' and planned_at <= now()
       order by planned_at limit 1;
      if found then
        min_left := case s.kind when 'challenge' then interval '10 minutes' else interval '5 minutes' end;
        if ev.ends_at - now() < min_left then
          update event_surprises set status = 'skipped' where id = s.id;
        else
          perform public.activate_surprise(s.id);
          n := n + 1;
        end if;
      end if;
    end if;

    -- farra parada: 30 minutos sem nada → um ponto em dobro extra (no máximo 1 por farra)
    if not exists (select 1 from event_surprises where event_id = ev.id and status in ('active', 'paused'))
       and not exists (select 1 from event_surprises where event_id = ev.id and origin = 'quiet')
       and ev.ends_at - now() >= interval '10 minutes' then
      select greatest(ev.starts_at,
                      coalesce((select max(created_at) from activities where event_id = ev.id and status <> 'cancelled'), ev.starts_at),
                      coalesce((select max(started_at) from event_surprises where event_id = ev.id), ev.starts_at))
        into last_at;
      if last_at <= now() - interval '30 minutes' then
        insert into event_surprises(event_id, kind, origin, duration_s, planned_at)
        values (ev.id, 'double', 'quiet', 600, now()) returning * into s;
        perform public.activate_surprise(s.id);
        n := n + 1;
      end if;
    end if;
  end loop;
  return n;
end $$;

-- Farra encerrada: surpresas em andamento acabam (as que esperam confirmação continuam esperando)
create or replace function public.events_end_surprises()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'ended' and old.status <> 'ended' then
    update event_surprises set status = 'skipped' where event_id = new.id and status = 'scheduled';
    update event_surprises set status = 'expired', deadline = null where event_id = new.id and status = 'active';
  end if;
  return new;
end $$;
drop trigger if exists events_end_surprises on public.events;
create trigger events_end_surprises after update of status on public.events
  for each row execute function public.events_end_surprises();

-- ---------------------------------------------------------------------
-- 10. Permissões
-- ---------------------------------------------------------------------
revoke execute on function public.settle_activity(uuid, boolean, uuid, text) from public, anon, authenticated;
revoke execute on function public.rejections_needed(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.surprise_sync(uuid) from public, anon, authenticated;
revoke execute on function public.surprise_after_decision(uuid) from public, anon, authenticated;
revoke execute on function public.schedule_surprises(uuid) from public, anon, authenticated;
revoke execute on function public.activate_surprise(uuid) from public, anon, authenticated;
revoke execute on function public.events_end_surprises() from public, anon, authenticated;
revoke execute on function public.surprise_eligible(uuid) from public, anon;
revoke execute on function public.run_surprises(uuid) from public, anon;
revoke execute on function public.claim_surprise(uuid, uuid, text) from public, anon;
grant execute on function public.surprise_eligible(uuid) to authenticated;
grant execute on function public.run_surprises(uuid) to authenticated;
grant execute on function public.claim_surprise(uuid, uuid, text) to authenticated;
grant execute on function public.surprise_catalog() to authenticated;
grant execute on function public.log_activity(uuid, text, uuid, text) to authenticated;
grant execute on function public.confirm_activity(uuid, public.confirmation_decision) to authenticated;
grant execute on function public.undo_activity(uuid) to authenticated;
grant execute on function public.resolve_activity(uuid, boolean) to authenticated;
grant execute on function public.admin_update_event_rule(uuid, numeric) to authenticated;

-- Relógio do banco: a cada minuto liga/desliga as surpresas (se o pg_cron existir).
-- Sem pg_cron o app faz isso enquanto alguém está com a farra aberta.
do $$
begin
  create extension if not exists pg_cron;
  perform cron.schedule('farra-surpresas', '* * * * *', 'select public.run_surprises()');
exception when others then
  raise notice 'pg_cron indisponível (%). O app liga as surpresas quando alguém abrir a farra.', sqlerrm;
end $$;

-- >>>>> 20261215000017_beijar_nave.sql
-- =====================================================================
-- FARRA — Migração 17: "Momento especial" vira "Beijar nave" (+60)
-- e entra "Ficar de casal" (−30). Vale para farras novas, grupos que já
-- existem e farras ao vivo. Registros antigos mantêm os pontos da hora.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
create or replace function public.default_scoring_rules()
returns jsonb language sql immutable as $$
  select '[
    {"activity_key":"chegar","label":"Chegar em alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":1},
    {"activity_key":"fora","label":"Tomar um fora","base_points":-2,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":2},
    {"activity_key":"beijo","label":"Beijar alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":3},
    {"activity_key":"selinho","label":"Selinho","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":4},
    {"activity_key":"momento_especial","label":"Beijar nave","base_points":6,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":5},
    {"activity_key":"final_feliz","label":"Final feliz","base_points":7,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":6},
    {"activity_key":"fechar_festa","label":"Fechar a festa","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":7},
    {"activity_key":"dar_pt","label":"Dar PT","base_points":-5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":8},
    {"activity_key":"perder_coisa","label":"Perder celular, chave ou carteira","base_points":-4,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":9},
    {"activity_key":"drink","label":"Bebida","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":true,"sort_order":10},
    {"activity_key":"shot","label":"Shot","base_points":1.5,"requires_confirmation":false,"is_private":false,"adults_only":true,"sort_order":11},
    {"activity_key":"passar_mal","label":"Passar mal","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":false,"sort_order":12},
    {"activity_key":"ficar_casal","label":"Ficar de casal","base_points":-3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":13}
  ]'::jsonb
$$;

-- grupos: renomeia (se ainda estiver no padrão antigo) e acrescenta "Ficar de casal"
update public.groups g
   set scoring_rules = (
     select jsonb_agg(case when x->>'activity_key' = 'momento_especial' and x->>'label' = 'Momento especial'
                           then x || '{"label":"Beijar nave","base_points":6}'::jsonb else x end order by o)
     from jsonb_array_elements(g.scoring_rules) with ordinality t(x, o))
 where g.scoring_rules @> '[{"activity_key":"momento_especial","label":"Momento especial"}]';

update public.groups g
   set scoring_rules = g.scoring_rules || '[{"activity_key":"ficar_casal","label":"Ficar de casal","base_points":-3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":13}]'::jsonb
 where not g.scoring_rules @> '[{"activity_key":"ficar_casal"}]';

-- farras ao vivo
update public.event_rules er
   set label = 'Beijar nave', base_points = 6
  from public.events e
 where e.id = er.event_id and e.status = 'active'
   and er.activity_key = 'momento_especial' and er.label = 'Momento especial';

insert into public.event_rules(event_id, activity_key, label, base_points, sort_order)
select e.id, 'ficar_casal', 'Ficar de casal', -3, 13
  from public.events e where e.status = 'active'
on conflict (event_id, activity_key) do nothing;

-- >>>>> 20261215000018_chegada_denuncia.sql
-- =====================================================================
-- FARRA — Migração 18: "Chegar em alguém" com resultado (Beijou, Tomou fora,
-- Beijou nave) e Denúncia (Ficou de casal −30, Revogar ponto).
-- Rode depois da atualizar_surpresas.sql e da atualizar_beijar_nave.sql.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
alter table public.activities add column if not exists approach_id uuid;
alter table public.activities add column if not exists reported_by uuid;
alter table public.activities add column if not exists revokes_activity_id uuid;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'activities_approach_id_fkey') then
    alter table public.activities add constraint activities_approach_id_fkey
      foreign key (approach_id) references public.activities(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'activities_reported_by_fkey') then
    alter table public.activities add constraint activities_reported_by_fkey
      foreign key (reported_by) references public.profiles(id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'activities_revokes_activity_id_fkey') then
    alter table public.activities add constraint activities_revokes_activity_id_fkey
      foreign key (revokes_activity_id) references public.activities(id) on delete cascade;
  end if;
end $$;
create index if not exists activities_approach_idx on public.activities(approach_id) where approach_id is not null;
create index if not exists activities_revokes_idx on public.activities(revokes_activity_id) where revokes_activity_id is not null;

-- "Ficar de casal" agora vem de denúncia de um amigo e sempre precisa de confirmação
update public.groups g
   set scoring_rules = (
     select jsonb_agg(case when x->>'activity_key' = 'ficar_casal'
                           then x || '{"requires_confirmation":true}'::jsonb else x end order by o)
     from jsonb_array_elements(g.scoring_rules) with ordinality t(x, o))
 where g.scoring_rules @> '[{"activity_key":"ficar_casal","requires_confirmation":false}]';
update public.event_rules er set requires_confirmation = true
  from public.events e
 where e.id = er.event_id and e.status = 'active' and er.activity_key = 'ficar_casal';

create or replace function public.log_activity(
  p_event_id uuid, p_activity_key text, p_client_id uuid, p_note text default null)
returns public.activities language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  ev events;
  rule event_rules;
  act activities;
  dbl event_surprises;
  v_approach uuid;
  v_status activity_status;
  v_label text;
  m record;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if p_client_id is null then raise exception 'FARRA: client_id obrigatório'; end if;

  select * into act from activities where client_id = p_client_id;
  if found then
    if act.user_id <> uid then raise exception 'FARRA: registro inválido'; end if;
    return act; -- já registrado (reenvio após reconexão)
  end if;

  select * into ev from events where id = p_event_id;
  if not found then raise exception 'FARRA: farra não encontrada' using errcode = 'P0001'; end if;
  if ev.status <> 'active' then raise exception 'FARRA: esta farra já foi encerrada' using errcode = 'P0001'; end if;
  if not exists (select 1 from event_participants where event_id = ev.id and user_id = uid) then
    raise exception 'FARRA: você não está nesta farra' using errcode = 'P0001';
  end if;

  if p_activity_key like 'desafio\_%' then
    raise exception 'FARRA: desafio surpresa se marca no card do desafio' using errcode = 'P0001';
  end if;
  select * into rule from event_rules where event_id = ev.id and activity_key = p_activity_key;
  if not found then raise exception 'FARRA: atividade desconhecida' using errcode = 'P0001'; end if;

  if rule.adults_only and not exists (select 1 from profiles where id = uid and public.is_adult(birth_date)) then
    raise exception 'FARRA: disponível apenas para maiores de 18 anos' using errcode = 'P0001';
  end if;

  -- proteção contra toques repetidos / spam
  if exists (select 1 from activities where user_id = uid and rule_id = rule.id
             and created_at > now() - interval '3 seconds') then
    raise exception 'FARRA: calma! Você acabou de registrar isso' using errcode = 'P0001';
  end if;
  if (select count(*) from activities where user_id = uid and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'FARRA: muitos registros em pouco tempo' using errcode = 'P0001';
  end if;

  -- Beijou / Tomou fora / Beijou nave: só como resultado de uma chegada ainda sem resultado
  if rule.activity_key in ('beijo', 'fora', 'momento_especial') then
    select c.id into v_approach from activities c join event_rules cr on cr.id = c.rule_id
     where c.event_id = ev.id and c.user_id = uid and cr.activity_key = 'chegar'
       and c.status not in ('cancelled', 'rejected')
       and not exists (select 1 from activities r where r.approach_id = c.id and r.status not in ('cancelled', 'rejected'))
     order by c.created_at desc limit 1;
    if v_approach is null then
      raise exception 'FARRA: primeiro toque em "Chegar em alguém"' using errcode = 'P0001';
    end if;
  end if;
  if rule.activity_key = 'ficar_casal' then
    raise exception 'FARRA: "Ficar de casal" é marcado por um amigo, na Denúncia' using errcode = 'P0001';
  end if;

  -- ponto em dobro valendo para esta atividade? (pausado também vale: o tempo só está parado)
  select * into dbl from event_surprises
   where event_id = ev.id and kind = 'double' and rule_id = rule.id
     and (status = 'paused' or (status = 'active' and deadline > now()))
   limit 1 for update;

  v_status := case when rule.requires_confirmation or dbl.id is not null then 'pending' else 'valid' end;

  insert into activities(event_id, user_id, rule_id, note, client_id, status, is_private, bonus_multiplier, surprise_id, approach_id)
  values (ev.id, uid, rule.id, left(p_note, 280), p_client_id, v_status, rule.is_private,
          case when dbl.id is not null then 2 else 1 end, dbl.id, v_approach)
  returning * into act;

  if v_status = 'valid' and rule.base_points <> 0 then
    perform public.settle_activity(act.id, true, uid, 'activity');
  end if;

  if v_status = 'pending' then
    v_label := rule.label || case when dbl.id is not null then ' (em dobro)' else '' end;
    for m in select user_id from event_participants where event_id = ev.id and user_id <> uid loop
      perform public.notify(m.user_id, 'confirmation.requested',
        jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', v_label));
    end loop;
  end if;

  if dbl.id is not null then perform public.surprise_sync(dbl.id); end if;
  return act;
end $$;

-- Tira os pontos de um registro que a galera disse que não aconteceu
create or replace function public.revoke_activity(p_act uuid, p_by uuid)
returns void language plpgsql security definer set search_path = public as $$
declare act activities; r record;
begin
  select * into act from activities where id = p_act for update;
  if not found or act.status in ('cancelled', 'rejected') then return; end if;
  perform public.settle_activity(act.id, false, p_by, 'revoked');
  update activities set status = 'cancelled' where id = act.id;
  insert into audit_logs(actor_id, group_id, event_id, action, details)
  select p_by, e.group_id, e.id, 'activity.revoked_by_report', jsonb_build_object('activity_id', act.id, 'user_id', act.user_id)
    from events e where e.id = act.event_id;
  perform public.surprise_after_decision(act.id);
  for r in select id from activities where approach_id = act.id and status not in ('cancelled', 'rejected') loop
    perform public.settle_activity(r.id, false, p_by, 'revoked');
    update activities set status = 'cancelled' where id = r.id;
  end loop;
end $$;

-- Denúncia: "ficou_casal" (−30 para quem ficou) ou "revogar" (um registro que não aconteceu)
create or replace function public.report_activity(
  p_event_id uuid, p_target uuid, p_kind text, p_client_id uuid, p_activity_id uuid default null)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); ev events; rule event_rules; target activities; act activities;
        tr event_rules; v_label text; m record;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  if p_client_id is null then raise exception 'FARRA: client_id obrigatório'; end if;
  select * into act from activities where client_id = p_client_id;
  if found then
    if act.reported_by is distinct from uid then raise exception 'FARRA: registro inválido'; end if;
    return act;
  end if;

  select * into ev from events where id = p_event_id;
  if not found then raise exception 'FARRA: farra não encontrada' using errcode = 'P0001'; end if;
  if ev.status <> 'active' then raise exception 'FARRA: esta farra já foi encerrada' using errcode = 'P0001'; end if;
  if not exists (select 1 from event_participants where event_id = ev.id and user_id = uid) then
    raise exception 'FARRA: você não está nesta farra' using errcode = 'P0001';
  end if;
  if p_target = uid then raise exception 'FARRA: não dá para denunciar você mesmo' using errcode = 'P0001'; end if;
  if not exists (select 1 from event_participants where event_id = ev.id and user_id = p_target) then
    raise exception 'FARRA: essa pessoa não está nesta farra' using errcode = 'P0001';
  end if;
  if (select count(*) from activities where reported_by = uid and created_at > now() - interval '1 minute') >= 5 then
    raise exception 'FARRA: muitas denúncias em pouco tempo' using errcode = 'P0001';
  end if;

  if p_kind = 'ficou_casal' then
    select * into rule from event_rules where event_id = ev.id and activity_key = 'ficar_casal';
    if not found then
      insert into event_rules(event_id, activity_key, label, base_points, requires_confirmation, sort_order)
      values (ev.id, 'ficar_casal', 'Ficar de casal', -3, true, 13) returning * into rule;
    end if;
    if exists (select 1 from activities where event_id = ev.id and user_id = p_target and rule_id = rule.id
               and status in ('pending', 'valid', 'confirmed')) then
      raise exception 'FARRA: essa pessoa já foi marcada como "ficou de casal" nesta farra' using errcode = 'P0001';
    end if;
    v_label := rule.label;
  elsif p_kind = 'revogar' then
    select * into target from activities where id = p_activity_id for update;
    if not found or target.event_id <> ev.id or target.user_id <> p_target then
      raise exception 'FARRA: registro não encontrado' using errcode = 'P0001';
    end if;
    if target.status not in ('valid', 'confirmed') or target.reported_by is not null or target.is_private then
      raise exception 'FARRA: esse registro não pode ser revogado' using errcode = 'P0001';
    end if;
    if exists (select 1 from activities where revokes_activity_id = target.id and status = 'pending') then
      raise exception 'FARRA: já existe uma denúncia aberta para esse registro' using errcode = 'P0001';
    end if;
    select * into tr from event_rules where id = target.rule_id;
    insert into event_rules(event_id, activity_key, label, base_points, requires_confirmation, sort_order)
    values (ev.id, 'denuncia_revogar', 'Revogar ponto', 0, true, 950)
    on conflict (event_id, activity_key) do update set requires_confirmation = true
    returning * into rule;
    v_label := 'Revogar: ' || tr.label;
  else
    raise exception 'FARRA: tipo de denúncia inválido' using errcode = 'P0001';
  end if;

  insert into activities(event_id, user_id, rule_id, note, client_id, status, is_private, reported_by, revokes_activity_id)
  values (ev.id, p_target, rule.id, left(v_label, 280), p_client_id, 'pending', false, uid,
          case when p_kind = 'revogar' then target.id end)
  returning * into act;

  for m in select user_id from event_participants where event_id = ev.id and user_id <> uid loop
    perform public.notify(m.user_id, case when m.user_id = p_target then 'report.received' else 'confirmation.requested' end,
      jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', 'Denúncia: ' || v_label));
  end loop;
  return act;
end $$;

create or replace function public.confirm_activity(p_activity_id uuid, p_decision public.confirmation_decision)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); act activities; ev events; rule event_rules; neg int; v_final activity_status;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  select * into act from activities where id = p_activity_id for update;
  if not found then raise exception 'FARRA: registro não encontrado' using errcode = 'P0001'; end if;
  if act.reported_by is not null then
    if act.reported_by = uid then
      raise exception 'FARRA: quem fez a denúncia não vota nela' using errcode = 'P0001';
    end if;
    if act.user_id = uid and p_decision = 'confirmed' then
      raise exception 'FARRA: você não pode confirmar uma denúncia contra você (mas pode negar)' using errcode = 'P0001';
    end if;
  elsif act.user_id = uid then
    raise exception 'FARRA: você não pode confirmar a própria atividade' using errcode = 'P0001';
  end if;
  if not exists (select 1 from event_participants where event_id = act.event_id and user_id = uid) then
    raise exception 'FARRA: só quem está na farra pode confirmar' using errcode = 'P0001';
  end if;
  if act.status <> 'pending' then
    raise exception 'FARRA: esta atividade não está aguardando confirmação' using errcode = 'P0001';
  end if;
  if exists (select 1 from activity_confirmations where activity_id = act.id and confirmer_id = uid) then
    raise exception 'FARRA: você já respondeu este registro' using errcode = 'P0001';
  end if;

  select * into ev from events where id = act.event_id;
  select * into rule from event_rules where id = act.rule_id;

  insert into activity_confirmations(activity_id, confirmer_id, decision) values (act.id, uid, p_decision);

  if p_decision = 'confirmed' then
    update activities set status = 'confirmed' where id = act.id returning * into act;
    perform public.settle_activity(act.id, true, uid, 'confirmation');
    if act.revokes_activity_id is not null then
      perform public.revoke_activity(act.revokes_activity_id, uid);
    end if;
    perform public.notify(act.user_id, case when act.reported_by is not null then 'report.confirmed' else 'confirmation.confirmed' end,
      jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', rule.label));
  else
    select count(*) into neg from activity_confirmations
     where activity_id = act.id and decision in ('rejected', 'disputed');
    if neg >= public.rejections_needed(act.event_id, coalesce(act.reported_by, act.user_id)) then
      v_final := case when exists (select 1 from activity_confirmations where activity_id = act.id and decision = 'disputed')
                    then 'disputed' else 'rejected' end;
      update activities set status = v_final where id = act.id returning * into act;
      perform public.notify(coalesce(act.reported_by, act.user_id), case when act.reported_by is not null then 'report.rejected' else 'confirmation.' || v_final::text end,
        jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', rule.label));
    else
      perform public.notify(coalesce(act.reported_by, act.user_id), case when act.reported_by is not null then 'report.rejected_once' else 'confirmation.rejected_once' end,
        jsonb_build_object('activity_id', act.id, 'event_id', ev.id, 'by', uid, 'label', rule.label));
    end if;
  end if;

  perform public.surprise_after_decision(act.id);
  select * into act from activities where id = act.id;
  return act;
end $$;

create or replace function public.undo_activity(p_activity_id uuid)
returns public.activities language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); act activities; ev events; net numeric; is_admin boolean; r record;
begin
  if uid is null then raise exception 'FARRA: não autenticado'; end if;
  select * into act from activities where id = p_activity_id for update;
  if not found then raise exception 'FARRA: registro não encontrado' using errcode = 'P0001'; end if;
  select * into ev from events where id = act.event_id;
  is_admin := exists (select 1 from group_members where group_id = ev.group_id and user_id = uid and role in ('owner','admin'));

  if not (is_admin or (ev.status = 'active' and ((act.reported_by is null and act.user_id = uid)
                                        or (act.reported_by = uid and act.status = 'pending')))) then
    raise exception 'FARRA: você não pode desfazer este registro' using errcode = 'P0001';
  end if;
  if act.status in ('cancelled', 'rejected') then return act; end if;

  select coalesce(sum(points), 0) into net from score_transactions where activity_id = act.id;
  perform public.settle_activity(act.id, false, uid, case when act.user_id = uid or act.reported_by = uid then 'undo' else 'admin_correction' end);
  update activities set status = 'cancelled' where id = act.id returning * into act;

  if act.user_id <> uid and act.reported_by is distinct from uid then
    insert into audit_logs(actor_id, group_id, event_id, action, details)
    values (uid, ev.group_id, ev.id, 'activity.cancelled_by_admin',
            jsonb_build_object('activity_id', act.id, 'user_id', act.user_id, 'points_reverted', net));
  end if;
  perform public.surprise_after_decision(act.id);
  -- desfez a chegada: o resultado dela vai junto
  for r in select id from activities where approach_id = act.id and status not in ('cancelled', 'rejected') loop
    perform public.settle_activity(r.id, false, uid, 'undo');
    update activities set status = 'cancelled' where id = r.id;
  end loop;
  return act;
end $$;

-- membros não criam atividades com nomes reservados
create or replace function public.event_rules_before_insert()
returns trigger language plpgsql as $$
begin
  if current_user = 'authenticated' then
    if new.activity_key like 'desafio\_%' or new.activity_key like 'denuncia\_%' then
      raise exception 'FARRA: esse nome é reservado' using errcode = 'P0001';
    end if;
    if not public.is_group_admin((select group_id from events where id = new.event_id)) then
      new.is_custom := true;
      new.requires_confirmation := true;   -- personalizadas criadas por membros precisam de confirmação
      if abs(new.base_points) > 10 then
        raise exception 'FARRA: pontuação personalizada deve ficar entre -10 e +10' using errcode = 'P0001';
      end if;
    end if;
  end if;
  return new;
end $$;

revoke execute on function public.revoke_activity(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.report_activity(uuid, uuid, text, uuid, uuid) from public, anon;
grant execute on function public.report_activity(uuid, uuid, text, uuid, uuid) to authenticated;
grant execute on function public.log_activity(uuid, text, uuid, text) to authenticated;
grant execute on function public.confirm_activity(uuid, public.confirmation_decision) to authenticated;
grant execute on function public.undo_activity(uuid) to authenticated;
