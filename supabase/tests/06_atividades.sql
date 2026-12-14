-- Testes das atividades padrão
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
 ('a1100000-0000-0000-0000-000000000001','a1@x.com','{"username":"dono","birth_date":"1995-01-01"}'),
 ('a1100000-0000-0000-0000-000000000002','a2@x.com','{"username":"membro","birth_date":"1995-01-01"}');
select pg_temp.as_user('a1100000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('a1200000-0000-0000-0000-000000000001', 'Atividades');
insert into group_invites(group_id, code) values ('a1200000-0000-0000-0000-000000000001', 'ATIVIDADES');
select pg_temp.check(not exists (select 1 from groups g, jsonb_array_elements(g.scoring_rules) r where r->>'activity_key' in ('memoria','situacao_negativa')), 'grupo novo sem Memória e Situação negativa');
select pg_temp.as_user('a1100000-0000-0000-0000-000000000002');
select join_group_with_code('ATIVIDADES');

-- membro comum (não admin) começa a farra
insert into events(id, group_id, name, ends_at) values ('a1300000-0000-0000-0000-000000000001','a1200000-0000-0000-0000-000000000001','Sexta', now() + interval '4 hours');
select pg_temp.check((select count(*) from event_rules where event_id='a1300000-0000-0000-0000-000000000001' and is_custom) = 0, 'farra de membro comum: atividades padrão não viram personalizadas');
select log_activity('a1300000-0000-0000-0000-000000000001','dar_pt', gen_random_uuid());
select log_activity('a1300000-0000-0000-0000-000000000001','perder_coisa', gen_random_uuid());
select log_activity('a1300000-0000-0000-0000-000000000001','fechar_festa', gen_random_uuid());
select pg_temp.check((select points from event_ranking('a1300000-0000-0000-0000-000000000001') where username='membro') = -85, 'Dar PT -50, perder coisa -40, fechar a festa +5');
select log_activity('a1300000-0000-0000-0000-000000000001','final_feliz', gen_random_uuid());
select pg_temp.check((select status from activities a join event_rules r on r.id=a.rule_id where r.activity_key='final_feliz') = 'pending', 'final feliz espera um amigo confirmar');
select pg_temp.as_user('a1100000-0000-0000-0000-000000000001');
insert into event_participants(event_id, user_id) values ('a1300000-0000-0000-0000-000000000001', auth.uid());
select confirm_activity((select a.id from activities a join event_rules r on r.id=a.rule_id where r.activity_key='final_feliz'), 'confirmed');
select pg_temp.check((select points from event_ranking('a1300000-0000-0000-0000-000000000001') where username='membro') = -15, 'final feliz confirmado vale +70');
-- personalizada criada por membro comum continua precisando de confirmação
select pg_temp.as_user('a1100000-0000-0000-0000-000000000002');
insert into event_rules(event_id, activity_key, label, base_points) values ('a1300000-0000-0000-0000-000000000001','c_dancar','Dançar', 1);
select pg_temp.check((select requires_confirmation and is_custom from event_rules where activity_key='c_dancar'), 'personalizada de membro precisa de confirmação');
reset role;
\echo TODOS OS TESTES DE ATIVIDADES PASSARAM
