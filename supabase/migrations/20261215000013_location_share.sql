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
