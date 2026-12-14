-- FARRA — atualização segura (pode rodar mesmo se já rodou antes): migrações 5, 6 e 7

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
