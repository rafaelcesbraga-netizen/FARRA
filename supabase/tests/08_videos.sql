-- Testes de vídeos no álbum
\set ON_ERROR_STOP 1
create or replace function pg_temp.as_user(p uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', coalesce(p::text, ''), false); execute 'set role authenticated'; end $$;
create or replace function pg_temp.check(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond,false) then raise exception 'FALHOU: %', msg; end if; raise notice 'ok: %', msg; end $$;
create or replace function pg_temp.expect_error(sql text, msg text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then raise notice 'ok (bloqueado): % -> %', msg, sqlerrm; return; end;
  raise exception 'FALHOU (deveria bloquear): %', msg;
end $$;

insert into auth.users(id, email, raw_user_meta_data) values
 ('c9100000-0000-0000-0000-000000000001','v1@x.com','{"username":"cineasta","birth_date":"1995-01-01"}');
select pg_temp.as_user('c9100000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('c9200000-0000-0000-0000-000000000001', 'Vídeos');
insert into events(id, group_id, name, ends_at) values ('c9300000-0000-0000-0000-000000000001','c9200000-0000-0000-0000-000000000001','Show', now() + interval '4 hours');

\set base 'c9300000-0000-0000-0000-000000000001/c9100000-0000-0000-0000-000000000001'
insert into photos(event_id, uploader_id, storage_path, media_type, poster_path, duration_s)
values ('c9300000-0000-0000-0000-000000000001', auth.uid(), :'base' || '/v1.mp4', 'video', :'base' || '/v1-capa.jpg', 12.4);
select pg_temp.check((select media_type from photos) = 'video', 'vídeo curto entra no álbum');
select pg_temp.expect_error(format($f$insert into photos(event_id, uploader_id, storage_path, media_type, poster_path, duration_s) values ('c9300000-0000-0000-0000-000000000001', auth.uid(), %L, 'video', null, 40)$f$, :'base' || '/longo.mp4'), 'vídeo de 40s recusado');
select pg_temp.expect_error(format($f$insert into photos(event_id, uploader_id, storage_path, media_type) values ('c9300000-0000-0000-0000-000000000001', auth.uid(), %L, 'video')$f$, :'base' || '/semduracao.mp4'), 'vídeo sem duração recusado');
select pg_temp.expect_error(format($f$insert into photos(event_id, uploader_id, storage_path, media_type, poster_path, duration_s) values ('c9300000-0000-0000-0000-000000000001', auth.uid(), %L, 'video', 'outra/pasta/capa.jpg', 5)$f$, :'base' || '/v2.mp4'), 'capa precisa estar na pasta da pessoa');
select pg_temp.expect_error(format($f$insert into photos(event_id, uploader_id, storage_path, media_type) values ('c9300000-0000-0000-0000-000000000001', auth.uid(), %L, 'gif')$f$, :'base' || '/x.gif'), 'tipo desconhecido recusado');
update photos set caption = 'show!', media_type = 'image', duration_s = 99;
select pg_temp.check((select media_type = 'video' and duration_s = 12.4 and caption = 'show!' from photos), 'legenda muda, tipo e duração não');
insert into photos(event_id, uploader_id, storage_path, media_type, duration_s)
select 'c9300000-0000-0000-0000-000000000001', auth.uid(), :'base' || '/m' || g || '.mp4', 'video', 3 from generate_series(2, 20) g;
select pg_temp.expect_error(format($f$insert into photos(event_id, uploader_id, storage_path, media_type, duration_s) values ('c9300000-0000-0000-0000-000000000001', auth.uid(), %L, 'video', 3)$f$, :'base' || '/m21.mp4'), 'máximo de 20 vídeos por pessoa na farra');
insert into photos(event_id, uploader_id, storage_path) values ('c9300000-0000-0000-0000-000000000001', auth.uid(), :'base' || '/foto.jpg');
select pg_temp.check((select count(*) from photos where media_type = 'image') = 1, 'fotos continuam sem limite de vídeo');
reset role;
select pg_temp.check((select file_size_limit from storage.buckets where id = 'event-photos') = 31457280, 'armazenamento aceita até 30 MB');
\echo TODOS OS TESTES DE VIDEOS PASSARAM
