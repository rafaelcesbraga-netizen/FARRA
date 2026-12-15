-- Testes: Chegar em alguém com resultado e Denúncia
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
create or replace function pg_temp.pts(u text) returns numeric language sql as $$
  select coalesce((select points from public.event_ranking('c1300000-0000-0000-0000-000000000001') where username = u), 0) $$;
create or replace function pg_temp.act(c text) returns uuid language sql as $$
  select id from public.activities where client_id = c::uuid $$;

insert into auth.users(id, email, raw_user_meta_data) values
 ('c1100000-0000-0000-0000-000000000001','c1@x.com','{"username":"ana","birth_date":"1995-01-01"}'),
 ('c1100000-0000-0000-0000-000000000002','c2@x.com','{"username":"beto","birth_date":"1995-01-01"}'),
 ('c1100000-0000-0000-0000-000000000003','c3@x.com','{"username":"caio","birth_date":"1995-01-01"}');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('c1200000-0000-0000-0000-000000000001', 'Chegadas');
insert into group_invites(group_id, code) values ('c1200000-0000-0000-0000-000000000001', 'CHEGADAS');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000002'); select join_group_with_code('CHEGADAS');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000003'); select join_group_with_code('CHEGADAS');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000001');
insert into events(id, group_id, name, ends_at) values
 ('c1300000-0000-0000-0000-000000000001','c1200000-0000-0000-0000-000000000001','Sábado', now() + interval '1 hour');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000002');
insert into event_participants(event_id, user_id) values ('c1300000-0000-0000-0000-000000000001', auth.uid());
select pg_temp.as_user('c1100000-0000-0000-0000-000000000003');
insert into event_participants(event_id, user_id) values ('c1300000-0000-0000-0000-000000000001', auth.uid());

-- ---------- chegada ----------
select pg_temp.as_user('c1100000-0000-0000-0000-000000000002');
select pg_temp.expect_error($$select log_activity('c1300000-0000-0000-0000-000000000001','beijo', gen_random_uuid())$$, 'beijar sem chegar antes');
select pg_temp.expect_error($$select log_activity('c1300000-0000-0000-0000-000000000001','fora', gen_random_uuid())$$, 'tomar fora sem chegar antes');
select log_activity('c1300000-0000-0000-0000-000000000001','chegar','c1400000-0000-0000-0000-000000000001');
select pg_temp.check(pg_temp.pts('beto') = 30, 'chegar sozinho +30');
select log_activity('c1300000-0000-0000-0000-000000000001','beijo','c1400000-0000-0000-0000-000000000002');
select pg_temp.check(pg_temp.pts('beto') = 60, 'chegou e beijou = 60');
select pg_temp.check((select approach_id from activities where id = pg_temp.act('c1400000-0000-0000-0000-000000000002')) = pg_temp.act('c1400000-0000-0000-0000-000000000001'), 'beijo ligado à chegada');
select pg_temp.expect_error($$select log_activity('c1300000-0000-0000-0000-000000000001','fora', gen_random_uuid())$$, 'só 1 resultado por chegada');
select pg_temp.expect_error($$select log_activity('c1300000-0000-0000-0000-000000000001','ficar_casal', gen_random_uuid())$$, 'ficar de casal não é pela grade');
-- chegou de novo e tomou fora: +30 -20
reset role; update activities set created_at = created_at - interval '1 minute'; select pg_temp.as_user('c1100000-0000-0000-0000-000000000002');
select log_activity('c1300000-0000-0000-0000-000000000001','chegar','c1400000-0000-0000-0000-000000000003');
select log_activity('c1300000-0000-0000-0000-000000000001','fora','c1400000-0000-0000-0000-000000000004');
select pg_temp.check(pg_temp.pts('beto') = 70, 'chegou e tomou fora = +10');
-- desfazer o resultado libera a chegada de novo
select undo_activity(pg_temp.act('c1400000-0000-0000-0000-000000000004'));
select pg_temp.check(pg_temp.pts('beto') = 90, 'desfez o fora');
-- beijar nave precisa de confirmação: +30 +60
select log_activity('c1300000-0000-0000-0000-000000000001','momento_especial','c1400000-0000-0000-0000-000000000005');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000001');
select confirm_activity(pg_temp.act('c1400000-0000-0000-0000-000000000005'), 'confirmed');
select pg_temp.check(pg_temp.pts('beto') = 150, 'chegou e beijou nave = +90 (fora desfeito)');
-- desfazer a chegada leva o resultado junto
select pg_temp.as_user('c1100000-0000-0000-0000-000000000002');
select undo_activity(pg_temp.act('c1400000-0000-0000-0000-000000000003'));
select pg_temp.check(pg_temp.pts('beto') = 60, 'desfez a chegada e a nave foi junto');

-- ---------- denúncia: ficou de casal ----------
select pg_temp.as_user('c1100000-0000-0000-0000-000000000001');
select pg_temp.expect_error($$select report_activity('c1300000-0000-0000-0000-000000000001', auth.uid(), 'ficou_casal', gen_random_uuid())$$, 'não denuncia a si mesmo');
select report_activity('c1300000-0000-0000-0000-000000000001','c1100000-0000-0000-0000-000000000002','ficou_casal','c1400000-0000-0000-0000-000000000006');
select pg_temp.check((select status = 'pending' and user_id = 'c1100000-0000-0000-0000-000000000002' from activities where id = pg_temp.act('c1400000-0000-0000-0000-000000000006')), 'denúncia fica pendente na conta do denunciado');
select pg_temp.check(pg_temp.pts('beto') = 60, 'ainda sem tirar ponto');
select pg_temp.expect_error($$select confirm_activity(pg_temp.act('c1400000-0000-0000-0000-000000000006'), 'confirmed')$$, 'quem denunciou não conta como confirmação');
select pg_temp.expect_error($$select report_activity('c1300000-0000-0000-0000-000000000001','c1100000-0000-0000-0000-000000000002','ficou_casal', gen_random_uuid())$$, 'não denuncia a mesma coisa duas vezes');
reset role;
select pg_temp.check(exists (select 1 from notifications where type='report.received' and user_id='c1100000-0000-0000-0000-000000000002'), 'denunciado foi avisado');
-- o próprio denunciado nega + mais um nega = derruba
select pg_temp.as_user('c1100000-0000-0000-0000-000000000002');
select pg_temp.expect_error($$select confirm_activity(pg_temp.act('c1400000-0000-0000-0000-000000000006'), 'confirmed')$$, 'denunciado não confirma');
select pg_temp.expect_error($$select undo_activity(pg_temp.act('c1400000-0000-0000-0000-000000000006'))$$, 'denunciado não apaga a denúncia');
select confirm_activity(pg_temp.act('c1400000-0000-0000-0000-000000000006'), 'rejected');
select pg_temp.check((select status from activities where id = pg_temp.act('c1400000-0000-0000-0000-000000000006')) = 'pending', '1 negação não derruba');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000003');
select confirm_activity(pg_temp.act('c1400000-0000-0000-0000-000000000006'), 'rejected');
select pg_temp.check((select status from activities where id = pg_temp.act('c1400000-0000-0000-0000-000000000006')) = 'rejected', 'denunciado + 1 negaram: derrubou');
-- nova denúncia, Caio confirma: -30
select pg_temp.as_user('c1100000-0000-0000-0000-000000000001');
select report_activity('c1300000-0000-0000-0000-000000000001','c1100000-0000-0000-0000-000000000002','ficou_casal','c1400000-0000-0000-0000-000000000007');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000003');
select confirm_activity(pg_temp.act('c1400000-0000-0000-0000-000000000007'), 'confirmed');
select pg_temp.check(pg_temp.pts('beto') = 30, 'ficou de casal confirmado: -30');

-- ---------- denúncia: revogar ponto ----------
select pg_temp.as_user('c1100000-0000-0000-0000-000000000003');
select report_activity('c1300000-0000-0000-0000-000000000001','c1100000-0000-0000-0000-000000000002','revogar','c1400000-0000-0000-0000-000000000008', pg_temp.act('c1400000-0000-0000-0000-000000000001'));
select pg_temp.expect_error($$select report_activity('c1300000-0000-0000-0000-000000000001','c1100000-0000-0000-0000-000000000002','revogar', gen_random_uuid(), pg_temp.act('c1400000-0000-0000-0000-000000000001'))$$, 'só uma denúncia aberta por registro');
select pg_temp.as_user('c1100000-0000-0000-0000-000000000001');
select confirm_activity(pg_temp.act('c1400000-0000-0000-0000-000000000008'), 'confirmed');
select pg_temp.check((select status from activities where id = pg_temp.act('c1400000-0000-0000-0000-000000000001')) = 'cancelled', 'registro revogado');
select pg_temp.check(pg_temp.pts('beto') = -30, 'revogou a 1ª chegada e o beijo dela (-60)');
-- quem denunciou pode retirar uma denúncia pendente
select report_activity('c1300000-0000-0000-0000-000000000001','c1100000-0000-0000-0000-000000000003','ficou_casal','c1400000-0000-0000-0000-000000000009');
select undo_activity(pg_temp.act('c1400000-0000-0000-0000-000000000009'));
select pg_temp.check((select status from activities where id = pg_temp.act('c1400000-0000-0000-0000-000000000009')) = 'cancelled', 'denúncia retirada');
select pg_temp.expect_error($$insert into event_rules(event_id, activity_key, label, base_points) values ('c1300000-0000-0000-0000-000000000001','denuncia_x','x',1)$$, 'nome reservado');
reset role;
\echo TODOS OS TESTES DE CHEGADA E DENUNCIA PASSARAM
