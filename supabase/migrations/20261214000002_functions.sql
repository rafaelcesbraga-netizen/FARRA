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
