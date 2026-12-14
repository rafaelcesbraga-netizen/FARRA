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
 ('f0000000-0000-0000-0000-000000000001','f1@x.com','{"username":"foto1","birth_date":"1995-01-01"}'),
 ('f0000000-0000-0000-0000-000000000002','f2@x.com','{"username":"foto2","birth_date":"1995-01-01"}'),
 ('f0000000-0000-0000-0000-000000000003','f3@x.com','{"username":"foto3","birth_date":"1995-01-01"}');
select pg_temp.as_user('f0000000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('f1000000-0000-0000-0000-000000000001','Rio de Janeiro');
insert into group_invites(group_id, code) values ('f1000000-0000-0000-0000-000000000001','RIORIO01');
select pg_temp.as_user('f0000000-0000-0000-0000-000000000002');
select join_group_with_code('RIORIO01');
select pg_temp.as_user('f0000000-0000-0000-0000-000000000001');
insert into events(id, group_id, name) values ('f2000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000001','Praia');
insert into event_participants values ('f2000000-0000-0000-0000-000000000001','f0000000-0000-0000-0000-000000000002', now());

insert into photos(id, event_id, uploader_id, storage_path, removal_requested_by) values
 ('f3000000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000001', auth.uid(), 'f2000000-0000-0000-0000-000000000001/f0000000-0000-0000-0000-000000000001/a.webp', '{f0000000-0000-0000-0000-000000000003}');
select pg_temp.check((select cardinality(removal_requested_by) = 0 from photos), 'não dá para forjar pedidos de remoção');
insert into photos(event_id, uploader_id, storage_path) values ('f2000000-0000-0000-0000-000000000001', auth.uid(), 'f2000000-0000-0000-0000-000000000001/f0000000-0000-0000-0000-000000000001/b.webp');
select pg_temp.expect_error($$insert into photos(event_id, uploader_id, storage_path) values ('f2000000-0000-0000-0000-000000000001', auth.uid(), 'outra/pasta/c.webp')$$, 'caminho precisa ser farra/usuario');

select pg_temp.as_user('f0000000-0000-0000-0000-000000000002');
select pg_temp.check((select count(*) from photos) = 2, 'participante vê o álbum');
select pg_temp.check((select count(*) from notifications where type='photo.new') = 1, 'aviso de foto nova sem spam (2 fotos, 1 aviso)');
insert into photo_likes(photo_id, user_id) values ('f3000000-0000-0000-0000-000000000001', auth.uid());
insert into comments(target_type, target_id, event_id, author_id, body) values ('photo','f3000000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000001', auth.uid(), 'que foto!');
select request_photo_removal('f3000000-0000-0000-0000-000000000001');
update photos set caption = 'hack';
select pg_temp.check((select count(*) from photos where caption='hack') = 0, 'não edita foto dos outros');
delete from photos where id = 'f3000000-0000-0000-0000-000000000001';
select pg_temp.check((select count(*) from photos) = 2, 'não apaga foto dos outros');
select pg_temp.expect_error($$insert into photos(event_id, uploader_id, storage_path) values ('f2000000-0000-0000-0000-000000000001', 'f0000000-0000-0000-0000-000000000001', 'f2000000-0000-0000-0000-000000000001/f0000000-0000-0000-0000-000000000001/x.webp')$$, 'não envia foto em nome de outro');

select pg_temp.as_user('f0000000-0000-0000-0000-000000000001');
select pg_temp.check((select count(*) from notifications where type='photo.removal_requested') = 1, 'autor recebe pedido de remoção');
update photos set caption = 'pôr do sol', allow_download = true where id = 'f3000000-0000-0000-0000-000000000001';
select pg_temp.check((select cardinality(removal_requested_by) = 1 and caption = 'pôr do sol' from photos where id='f3000000-0000-0000-0000-000000000001'), 'autor edita legenda, pedido continua registrado');
select pg_temp.check((select count(*) from photo_likes) = 1 and (select count(*) from comments) = 1, 'curtidas e comentários visíveis');

select pg_temp.as_user('f0000000-0000-0000-0000-000000000003');
select pg_temp.check((select count(*) from photos) = 0 and (select count(*) from comments) = 0 and (select count(*) from photo_likes) = 0, 'quem é de fora não vê fotos');
select pg_temp.expect_error($$select request_photo_removal('f3000000-0000-0000-0000-000000000001')$$, 'de fora não pede remoção');
\echo TODOS OS TESTES DE FOTOS PASSARAM
