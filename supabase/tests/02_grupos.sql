-- Testes de grupos: posse, convites diretos, arquivamento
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
 ('a0000000-0000-0000-0000-000000000001','dono@x.com','{"username":"dono","birth_date":"1990-01-01"}'),
 ('a0000000-0000-0000-0000-000000000002','amigo@x.com','{"username":"amigo","birth_date":"1990-01-01"}'),
 ('a0000000-0000-0000-0000-000000000003','outro@x.com','{"username":"outro","birth_date":"1990-01-01"}');

select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('b0000000-0000-0000-0000-000000000001', 'Diretoria');
-- convite direto para "amigo"
insert into group_invites(group_id, invited_user_id, max_uses, code) values ('b0000000-0000-0000-0000-000000000001','a0000000-0000-0000-0000-000000000002', 1, 'DIRETO01');
select pg_temp.check((select expires_at <= now() + interval '30 days' from group_invites where code='DIRETO01'), 'validade máxima 30 dias');

select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.expect_error($$select join_group_with_code('DIRETO01')$$, 'convite direto não serve para outra pessoa');

select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.check((select count(*) from notifications where type='invite.received') = 1, 'convidado recebe notificação');
select pg_temp.check((select count(*) from group_invites) = 1, 'convidado vê o próprio convite');
select join_group_with_code('direto01');
select pg_temp.expect_error($$select transfer_group_ownership('b0000000-0000-0000-0000-000000000001','a0000000-0000-0000-0000-000000000002')$$, 'membro não passa posse');

select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select pg_temp.expect_error($$delete from group_members where user_id = auth.uid()$$, 'dono não sai sem passar a posse');
select transfer_group_ownership('b0000000-0000-0000-0000-000000000001','a0000000-0000-0000-0000-000000000002');
select pg_temp.check((select role from group_members where user_id='a0000000-0000-0000-0000-000000000002') = 'owner', 'posse transferida');
select pg_temp.check((select role from group_members where user_id='a0000000-0000-0000-0000-000000000001') = 'admin', 'antigo dono vira admin');
select pg_temp.check((select count(*) from group_members where role='owner') = 1, 'um único dono');
delete from group_members where user_id = auth.uid();
select pg_temp.check((select count(*) from group_members) = 0, 'ex-dono consegue sair (e deixa de ver o grupo)');

select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
update groups set archived_at = now() where id = 'b0000000-0000-0000-0000-000000000001';
select pg_temp.expect_error($$insert into group_invites(group_id) values ('b0000000-0000-0000-0000-000000000001')$$, 'grupo arquivado não gera convite');
select pg_temp.expect_error($$insert into events(group_id, name) values ('b0000000-0000-0000-0000-000000000001', 'Teste')$$, 'grupo arquivado não cria farra');
select pg_temp.check(exists(select 1 from audit_logs where action='group.archived'), 'arquivamento auditado');
\echo TODOS OS TESTES DE GRUPOS PASSARAM
