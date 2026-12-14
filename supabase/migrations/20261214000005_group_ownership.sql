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
