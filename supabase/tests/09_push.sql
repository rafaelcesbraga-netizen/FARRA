-- Testes das notificações no celular (push)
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

-- imita o pg_net do Supabase guardando as chamadas
reset role;
create schema if not exists net;
create table if not exists net.calls (url text, body jsonb);
create or replace function net.http_post(url text, body jsonb, params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 1000)
returns bigint language sql as $$ insert into net.calls values (url, body) returning 1::bigint $$;
grant usage on schema net to authenticated, anon;

insert into auth.users(id, email, raw_user_meta_data) values
 ('d8100000-0000-0000-0000-000000000001','p1@x.com','{"username":"pushado","birth_date":"1995-01-01"}'),
 ('d8100000-0000-0000-0000-000000000002','p2@x.com','{"username":"bisbilhoteiro","birth_date":"1995-01-01"}');

select pg_temp.as_user('d8100000-0000-0000-0000-000000000001');
insert into push_subscriptions(user_id, endpoint, p256dh, auth) values (auth.uid(), 'https://web.push.apple.com/abc', 'k1', 'a1');
select pg_temp.expect_error($$insert into push_subscriptions(user_id, endpoint, p256dh, auth) values ('d8100000-0000-0000-0000-000000000002', 'https://x.com/y', 'k', 'a')$$, 'não cadastra celular de outra pessoa');
select pg_temp.expect_error($$select * from push_config$$, 'app não lê a senha do push');

select pg_temp.as_user('d8100000-0000-0000-0000-000000000002');
select pg_temp.check((select count(*) from push_subscriptions) = 0, 'não vê celulares dos outros');

reset role;
select public.notify('d8100000-0000-0000-0000-000000000001', 'ranking.leader', '{}');
select pg_temp.check((select count(*) from net.calls) = 1, 'aviso novo dispara o push');
select pg_temp.check((select body->'subscriptions'->0->>'endpoint' from net.calls) = 'https://web.push.apple.com/abc', 'push vai para o celular certo');
select pg_temp.check((select body->>'secret' from net.calls) = (select secret from push_config), 'leva a senha do servidor');
select public.notify('d8100000-0000-0000-0000-000000000002', 'ranking.leader', '{}');
select pg_temp.check((select count(*) from net.calls) = 1, 'quem não ativou não dispara nada');
select pg_temp.check((select count(*) from notifications) = 2, 'avisos dentro do app continuam normais');

set role anon;
select pg_temp.expect_error($$select public.remove_dead_push_subscriptions('errada', array['https://web.push.apple.com/abc'])$$, 'senha errada não apaga nada');
reset role;
select pg_temp.check(public.remove_dead_push_subscriptions((select secret from push_config), array['https://web.push.apple.com/abc']) = 1, 'servidor limpa celular que sumiu');
\echo TODOS OS TESTES DE PUSH PASSARAM
