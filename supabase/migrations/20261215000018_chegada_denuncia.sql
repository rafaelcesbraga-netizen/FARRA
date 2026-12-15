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
