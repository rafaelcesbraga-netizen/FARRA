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
