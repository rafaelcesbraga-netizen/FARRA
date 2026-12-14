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
