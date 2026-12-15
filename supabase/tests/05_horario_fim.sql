-- Testes do horário de término e encerramento automático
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
 ('f1000000-0000-0000-0000-000000000001','h1@x.com','{"username":"hora1","birth_date":"1995-01-01"}');
select pg_temp.as_user('f1000000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('f2000000-0000-0000-0000-000000000001', 'Relógio');

-- farra que já passou do horário de término
insert into events(id, group_id, name, starts_at, ends_at) values
 ('f3000000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000001','Vencida', now() - interval '3 hours', now() - interval '1 hour');
-- farra ainda no horário
insert into events(id, group_id, name, starts_at, ends_at) values
 ('f3000000-0000-0000-0000-000000000002','f2000000-0000-0000-0000-000000000001','No horário', now() - interval '1 hour', now() + interval '3 hours');

select pg_temp.expect_error($$select log_activity('f3000000-0000-0000-0000-000000000001','beijo', gen_random_uuid())$$, 'passou do horário: não registra mais');
select log_activity('f3000000-0000-0000-0000-000000000002','selinho', gen_random_uuid());
select pg_temp.check((select count(*) from activities where event_id='f3000000-0000-0000-0000-000000000002') = 1, 'dentro do horário registra normal');

select pg_temp.check(close_expired_events() = 1, 'encerra só a farra vencida');
select pg_temp.check((select status from events where id='f3000000-0000-0000-0000-000000000001') = 'ended', 'farra vencida marcada como encerrada');
select pg_temp.check((select ended_at = ends_at from events where id='f3000000-0000-0000-0000-000000000001'), 'fim registrado no horário marcado');
select pg_temp.check((select status from events where id='f3000000-0000-0000-0000-000000000002') = 'active', 'a outra continua ao vivo');
select pg_temp.check(close_expired_events() = 0, 'rodar de novo não muda nada');

select pg_temp.expect_error($$insert into events(group_id, name, starts_at, ends_at) values ('f2000000-0000-0000-0000-000000000001','Longa', now(), now() + interval '25 hours')$$, 'máximo de 24 horas');
select pg_temp.expect_error($$insert into events(group_id, name, starts_at, ends_at) values ('f2000000-0000-0000-0000-000000000001','Ao contrário', now(), now() - interval '1 minute')$$, 'fim antes do começo');
-- criador pode mudar o horário de término
update events set ends_at = now() + interval '5 hours' where id='f3000000-0000-0000-0000-000000000002';
select pg_temp.check((select ends_at > now() + interval '4 hours' from events where id='f3000000-0000-0000-0000-000000000002'), 'criador estende o horário');

reset role;
set role anon;
select pg_temp.expect_error($$select public.close_expired_events()$$, 'sem login não chama a função');
reset role;
\echo TODOS OS TESTES DE HORARIO PASSARAM
