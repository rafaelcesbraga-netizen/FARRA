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
