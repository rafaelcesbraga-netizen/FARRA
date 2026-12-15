-- Testes da localização no pedido de ajuda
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
 ('b7100000-0000-0000-0000-000000000001','l1@x.com','{"username":"perdido","birth_date":"1995-01-01"}'),
 ('b7100000-0000-0000-0000-000000000002','l2@x.com','{"username":"amigo","birth_date":"1995-01-01"}'),
 ('b7100000-0000-0000-0000-000000000003','l3@x.com','{"username":"curioso","birth_date":"1995-01-01"}');
select pg_temp.as_user('b7100000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('b7200000-0000-0000-0000-000000000001', 'Mapa');
insert into group_invites(group_id, code) values ('b7200000-0000-0000-0000-000000000001', 'MAPA');
insert into events(id, group_id, name, ends_at) values ('b7300000-0000-0000-0000-000000000001','b7200000-0000-0000-0000-000000000001','Rolê', now() + interval '4 hours');
select pg_temp.as_user('b7100000-0000-0000-0000-000000000002');
select join_group_with_code('MAPA');
insert into event_participants(event_id, user_id) values ('b7300000-0000-0000-0000-000000000001', auth.uid());
select pg_temp.as_user('b7100000-0000-0000-0000-000000000003');
select join_group_with_code('MAPA');
insert into event_participants(event_id, user_id) values ('b7300000-0000-0000-0000-000000000001', auth.uid());

select pg_temp.as_user('b7100000-0000-0000-0000-000000000001');
select pg_temp.expect_error($$insert into location_shares(event_id, sharer_id, viewer_id) values ('b7300000-0000-0000-0000-000000000001', auth.uid(), 'b7100000-0000-0000-0000-000000000002')$$, 'não cria compartilhamento direto na tabela');
select start_location_share('b7300000-0000-0000-0000-000000000001','b7100000-0000-0000-0000-000000000002');
select ask_for_help('b7300000-0000-0000-0000-000000000001','b7100000-0000-0000-0000-000000000002');
select pg_temp.check(update_my_location(-23.55, -46.63, 15) = 1, 'posição enviada');
select pg_temp.expect_error($$select update_my_location(123, 0)$$, 'recusa coordenada inválida');
select pg_temp.expect_error($$select start_location_share('b7300000-0000-0000-0000-000000000001', auth.uid())$$, 'não compartilha consigo mesmo');

select pg_temp.as_user('b7100000-0000-0000-0000-000000000002');
select pg_temp.check((select lat from location_shares) = -23.55, 'amigo escolhido vê a posição');
select pg_temp.check((select payload->>'share_id' from notifications where type='help.requested') = (select id::text from location_shares), 'aviso de ajuda leva ao mapa');
update location_shares set lat = 0; -- RLS: sem política de update, não muda nada
select pg_temp.check((select lat from location_shares) = -23.55, 'posição continua a mesma');

select pg_temp.as_user('b7100000-0000-0000-0000-000000000003');
select pg_temp.check((select count(*) from location_shares) = 0, 'outra pessoa da farra não vê nada');
select pg_temp.check(stop_location_share((select id from location_shares limit 1)) = 0, 'outra pessoa não consegue parar');

select pg_temp.as_user('b7100000-0000-0000-0000-000000000001');
select pg_temp.check(stop_location_share() = 1, 'quem pediu ajuda para de compartilhar');
select pg_temp.check(update_my_location(-23.56, -46.64) = 0, 'depois de parar não envia mais');
select start_location_share('b7300000-0000-0000-0000-000000000001','b7100000-0000-0000-0000-000000000002');
select pg_temp.check((select stopped_at is null from location_shares), 'pode recomeçar');
reset role;
update location_shares set expires_at = now() - interval '1 minute';
select pg_temp.as_user('b7100000-0000-0000-0000-000000000001');
select pg_temp.check(update_my_location(-23.56, -46.64) = 0, 'expira sozinho');
reset role;
set role anon;
select pg_temp.expect_error($$select count(*) from public.location_shares$$, 'sem login não lê nada');
reset role;
\echo TODOS OS TESTES DE LOCALIZACAO PASSARAM
