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
