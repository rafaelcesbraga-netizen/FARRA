-- Testes de farra: período pela data da farra, pedido de ajuda, atividade personalizada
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
 ('c0000000-0000-0000-0000-000000000001','u1@x.com','{"username":"bessa","first_name":"Bessa","birth_date":"1995-01-01"}'),
 ('c0000000-0000-0000-0000-000000000002','u2@x.com','{"username":"joao","first_name":"João","birth_date":"1995-01-01"}'),
 ('c0000000-0000-0000-0000-000000000003','u3@x.com','{"username":"pedro","birth_date":"1995-01-01"}');

select pg_temp.as_user('c0000000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('d0000000-0000-0000-0000-000000000001', 'Prudente');
insert into group_invites(group_id, code) values ('d0000000-0000-0000-0000-000000000001', 'PRUDENTE');
select pg_temp.as_user('c0000000-0000-0000-0000-000000000002');
select join_group_with_code('PRUDENTE');
select pg_temp.as_user('c0000000-0000-0000-0000-000000000003');
select join_group_with_code('PRUDENTE');

-- farra antiga (março) registrada agora
select pg_temp.as_user('c0000000-0000-0000-0000-000000000001');
insert into events(id, group_id, name, starts_at) values ('e0000000-0000-0000-0000-000000000001','d0000000-0000-0000-0000-000000000001','Carnaval', date_trunc('year', now()) + interval '2 months');
insert into event_participants(event_id, user_id) values ('e0000000-0000-0000-0000-000000000001','c0000000-0000-0000-0000-000000000002');
select log_activity('e0000000-0000-0000-0000-000000000001','chegar', gen_random_uuid());
select pg_temp.check((select points from group_ranking('d0000000-0000-0000-0000-000000000001', date_trunc('year', now())) where username='bessa') = 30, 'conta no ano da farra');
select pg_temp.check((select points from group_ranking('d0000000-0000-0000-0000-000000000001', now() - interval '1 day') where username='bessa') = 0, 'não conta na semana atual (farra é de março)');
select pg_temp.check((select points from circle_ranking(date_trunc('year', now())) where username='bessa') = 30, 'ranking geral por período');

-- pedido de ajuda
select ask_for_help('e0000000-0000-0000-0000-000000000001','c0000000-0000-0000-0000-000000000002');
select ask_for_help('e0000000-0000-0000-0000-000000000001','c0000000-0000-0000-0000-000000000002');
select pg_temp.expect_error($$select ask_for_help('e0000000-0000-0000-0000-000000000001','c0000000-0000-0000-0000-000000000003')$$, 'só chama quem está na farra');
select pg_temp.as_user('c0000000-0000-0000-0000-000000000002');
select pg_temp.check((select count(*) from notifications where type='help.requested') = 1, 'amigo avisado uma vez (sem spam)');
select pg_temp.as_user('c0000000-0000-0000-0000-000000000003');
select pg_temp.check((select count(*) from notifications where type='help.requested') = 0, 'ninguém mais fica sabendo');
select pg_temp.check((select count(*) from activities) = 1, 'pedido de ajuda não vira atividade pública');

-- pedro entra sozinho na farra e cria atividade personalizada
insert into event_participants(event_id, user_id) values ('e0000000-0000-0000-0000-000000000001', auth.uid());
insert into event_rules(event_id, activity_key, label, base_points) values ('e0000000-0000-0000-0000-000000000001','c_karaoke','Karaokê', 2);
select log_activity('e0000000-0000-0000-0000-000000000001','c_karaoke', gen_random_uuid());
select pg_temp.check((select status from activities where user_id = auth.uid()) = 'pending', 'personalizada aguarda confirmação');
select pg_temp.as_user('c0000000-0000-0000-0000-000000000002');
select confirm_activity((select id from activities where user_id='c0000000-0000-0000-0000-000000000003'), 'disputed');
select pg_temp.as_user('c0000000-0000-0000-0000-000000000001');
select resolve_activity((select id from activities where user_id='c0000000-0000-0000-0000-000000000003'), true);
select pg_temp.check((select points from event_ranking('e0000000-0000-0000-0000-000000000001') where username='pedro') = 20, 'admin resolve contestação e pontua');
\echo TODOS OS TESTES DE FARRAS PASSARAM
