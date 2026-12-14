-- FARRA — atualização da etapa 4 (fotos). Pode rodar mais de uma vez.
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
