-- Testes das regras principais (rodar num Postgres de teste após 00_supabase_stub.sql e as migrações).
-- Cada bloco falha com exceção se uma regra for violada.
\set ON_ERROR_STOP 1
create or replace function pg_temp.as_user(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p::text, ''), false);
  if p is null then execute 'set role anon'; else execute 'set role authenticated'; end if;
end $$;
create or replace function pg_temp.check(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond,false) then raise exception 'FALHOU: %', msg; end if; raise notice 'ok: %', msg; end $$;
create or replace function pg_temp.expect_error(sql text, msg text) returns void language plpgsql as $$
begin
  begin execute sql; exception when others then raise notice 'ok (bloqueado): % -> %', msg, sqlerrm; return; end;
  raise exception 'FALHOU (deveria bloquear): %', msg;
end $$;

-- usuários
insert into auth.users(id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a','rafa@x.com','{"username":"rafa","first_name":"Rafa","last_name":"Braga","birth_date":"1999-05-01"}'),
 ('00000000-0000-0000-0000-00000000000b','bruno@x.com','{"username":"bruno","first_name":"Bruno","birth_date":"2000-01-01"}'),
 ('00000000-0000-0000-0000-00000000000c','kim@x.com','{"username":"kim","first_name":"Kim","birth_date":"1998-01-01"}'),
 ('00000000-0000-0000-0000-00000000000d','estranho@x.com','{"username":"estranho","birth_date":"1990-01-01"}'),
 ('00000000-0000-0000-0000-00000000000e','google.user@gmail.com','{"full_name":"Joao Pedro Silva"}');

select pg_temp.check((select count(*) from profiles) = 5, 'cadastro cria perfis');
select pg_temp.check((select username from profiles where id='00000000-0000-0000-0000-00000000000e') = 'google.user', 'login Google gera username');
select pg_temp.check((select first_name||'/'||last_name from profiles where id='00000000-0000-0000-0000-00000000000e') = 'Joao/Pedro Silva', 'nome vindo do Google');
select pg_temp.check((select onboarded from profiles where username='rafa'), 'perfil completo marcado');
select pg_temp.check(not (select onboarded from profiles where username='google.user'), 'Google precisa completar perfil');
select pg_temp.expect_error($$insert into auth.users(email, raw_user_meta_data) values ('menor@x.com', jsonb_build_object('username','menor','birth_date', (current_date - 3000)::text))$$, 'menor de 18 não cadastra');
select pg_temp.expect_error($$insert into auth.users(email, raw_user_meta_data) values ('dup@x.com','{"username":"rafa","birth_date":"1990-01-01"}')$$, 'username duplicado');

-- rafa cria grupo
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into groups(id, name) values ('20000000-0000-0000-0000-000000000001', 'Os de Sempre');
select pg_temp.check((select role from group_members gm join groups g on g.id=gm.group_id where g.name='Os de Sempre' and user_id=auth.uid()) = 'owner', 'criador vira dono');
select pg_temp.check(jsonb_array_length((select scoring_rules from groups where name='Os de Sempre')) = 13, 'regras padrão no grupo');
insert into group_invites(group_id, code) select id, 'TESTE123' from groups where name='Os de Sempre';
select pg_temp.check(not username_available('bruno') and username_available('novo_nome'), 'disponibilidade de username');
select pg_temp.check((select count(*) from profiles) = 1, 'antes de dividir grupo, só vê o próprio perfil');

-- estranho não vê grupo
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select pg_temp.check((select count(*) from groups) = 0, 'estranho não vê grupo privado');
select pg_temp.check((select count(*) from group_invites) = 0, 'estranho não vê convites');
select pg_temp.expect_error($$insert into group_members(group_id,user_id) values ('20000000-0000-0000-0000-000000000001', auth.uid())$$, 'estranho não se adiciona');

-- bruno e kim entram pelo código
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.check((select valid from invite_preview('teste123')), 'prévia do convite');
select join_group_with_code('teste123');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select join_group_with_code('TESTE123');
select pg_temp.check((select count(*) from profiles) = 3, 'kim vê perfis de quem divide grupo');
update group_members set role='admin' where user_id=auth.uid();
select pg_temp.check((select role from group_members where user_id=auth.uid()) = 'member', 'papel continua member');

-- rafa revoga e convite expira
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
update group_invites set revoked_at = now() where code='TESTE123';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select pg_temp.expect_error($$select join_group_with_code('TESTE123')$$, 'convite revogado não funciona');

-- rafa cria farra com bruno e kim
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into events(id, group_id, name, event_type) select '30000000-0000-0000-0000-000000000001', id, 'Festa de sábado', 'festa' from groups where name='Os de Sempre';
insert into event_participants(event_id, user_id) select e.id, u from events e, unnest(array['00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000c']::uuid[]) u;
select pg_temp.check((select count(*) from event_rules) = 13, 'regras congeladas na farra');
select pg_temp.check((select score_multiplier from events) = 10, 'multiplicador 10x');
select pg_temp.expect_error($$insert into event_participants(event_id,user_id) values ('30000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000d')$$, 'não-membro não entra na farra');

-- registros de rafa
select log_activity((select id from events), 'chegar', '10000000-0000-0000-0000-000000000001');
select log_activity((select id from events), 'chegar', '10000000-0000-0000-0000-000000000001'); -- reenvio offline
select pg_temp.check((select count(*) from activities) = 1, 'reenvio com mesmo client_id não duplica');
select pg_temp.expect_error($$select log_activity((select id from events), 'chegar', gen_random_uuid())$$, 'toque repetido em 3s bloqueado');
select log_activity((select id from events), 'fora', gen_random_uuid());
select log_activity((select id from events), 'selinho', gen_random_uuid());
select log_activity((select id from events), 'drink', gen_random_uuid());
select pg_temp.check((select sum(points) from score_transactions where user_id=auth.uid()) = 20, 'pontos: 30 - 20 + 5 + 5 (bebida) = 20');
select log_activity((select id from events), 'final_feliz', '10000000-0000-0000-0000-0000000000aa');
select pg_temp.check((select sum(points) from score_transactions where user_id=auth.uid()) = 20, 'momento especial só pontua após confirmação');
select pg_temp.expect_error($$select confirm_activity('00000000-0000-0000-0000-000000000000'::uuid, 'confirmed')$$, 'atividade inexistente');
select pg_temp.expect_error($$select confirm_activity((select id from activities where client_id='10000000-0000-0000-0000-0000000000aa'), 'confirmed')$$, 'não confirma a própria');
select pg_temp.expect_error($$insert into score_transactions(user_id,group_id,event_id,points,reason) select auth.uid(), group_id, id, 9999, 'hack' from events$$, 'cliente não grava pontos direto');
select pg_temp.expect_error($$insert into activities(event_id,user_id,rule_id,client_id) select e.id, auth.uid(), r.id, gen_random_uuid() from events e join event_rules r on r.event_id=e.id limit 1$$, 'cliente não insere atividade direto');
update activities set status='confirmed' where client_id='10000000-0000-0000-0000-0000000000aa';
select pg_temp.check((select status from activities where client_id='10000000-0000-0000-0000-0000000000aa') = 'pending', 'cliente não altera status (sem política de update)');

-- kim vê, mas não vê o drink privado de rafa; confirma momento
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select pg_temp.check((select count(*) from activities) = 5, 'kim vê 5 atividades (bebida agora é pública)');
select pg_temp.check((select count(*) from notifications where type='confirmation.requested') = 1, 'kim recebeu pedido de confirmação');
select confirm_activity((select id from activities where client_id='10000000-0000-0000-0000-0000000000aa'), 'confirmed');
select pg_temp.check((select points from event_ranking((select id from events)) where username='rafa') = 90, 'após confirmação rafa tem 90 (final feliz +70)');
select pg_temp.check((select rank_position from event_ranking((select id from events)) where username='rafa') = 1, 'rafa em 1º');
select pg_temp.expect_error($$select confirm_activity((select id from activities where client_id='10000000-0000-0000-0000-0000000000aa'), 'confirmed')$$, 'não confirma duas vezes');
select log_activity((select id from events), 'chegar', gen_random_uuid());
select pg_temp.expect_error($$select undo_activity((select id from activities where client_id='10000000-0000-0000-0000-000000000001'))$$, 'kim não desfaz atividade de rafa');

-- rafa desfaz o beijo
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select undo_activity((select id from activities where client_id='10000000-0000-0000-0000-000000000001'));
select pg_temp.check((select points from event_ranking((select id from events)) where username='rafa') = 80, 'desfazer a chegada estorna 30 e o fora dela (-10 no total)');
select pg_temp.check((select count(*) from score_transactions where reason='undo') = 2, 'histórico preservado com estorno');

-- admin corrige regra: chegar vale 4 -> kim recalculado
select admin_update_event_rule((select id from event_rules where activity_key='chegar'), 4);
select pg_temp.check((select points from event_ranking((select id from events)) where username='kim') = 40, 'recálculo após correção (30 -> 40)');
select pg_temp.check(exists(select 1 from audit_logs where action='rule.points_changed'), 'correção registrada na auditoria');
select pg_temp.check((select points from group_ranking((select id from groups)) where username='rafa') = 80, 'ranking do grupo');
select pg_temp.check((select (my_home_stats()->>'total_points')::numeric) = 80, 'home: pontos');
select pg_temp.check((select (my_home_stats()->>'weekend_streak')::int) = 1, 'home: sequência de fim de semana');
select pg_temp.check((select (my_home_stats()->>'active_event_id')) is not null, 'home: farra ativa');

-- bruno não é admin: não corrige regra
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.expect_error($$select admin_update_event_rule((select id from event_rules where activity_key='chegar'), 100)$$, 'membro não corrige regra');
select pg_temp.expect_error($$insert into event_rules(event_id, activity_key, label, base_points) select id, 'mega', 'Mega', 500 from events$$, 'personalizada limitada a ±10');
insert into event_rules(event_id, activity_key, label, base_points) select id, 'karaoke', 'Karaokê', 2 from events;
select pg_temp.check((select requires_confirmation from event_rules where activity_key='karaoke'), 'personalizada de membro exige confirmação');
select pg_temp.expect_error($$update profiles set birth_date='2015-01-01' where id=auth.uid()$$, 'não muda data de nascimento');
update profiles set bio='oi', is_demo=true where id=auth.uid();
select pg_temp.check((select bio='oi' and not is_demo from profiles where id=auth.uid()), 'edita bio, mas não is_demo');
update profiles set bio='hack' where username='rafa';
select pg_temp.check((select bio is null from profiles where username='rafa'), 'não edita perfil dos outros');

-- encerrar farra bloqueia novos registros
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
update events set status='ended';
select pg_temp.check((select ended_at is not null from events), 'encerrar grava horário');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.expect_error($$select log_activity((select id from events), 'beijo', gen_random_uuid())$$, 'farra encerrada não aceita registro');

-- estranho não vê nada da farra, nem ranking
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select pg_temp.check((select count(*) from events) = 0 and (select count(*) from activities) = 0 and (select count(*) from score_transactions) = 0, 'estranho não vê farra/atividades/pontos');
select pg_temp.check((select count(*) from event_ranking((select id from events limit 1))) = 0, 'estranho não vê ranking');
select pg_temp.check((select count(*) from search_profiles('ra')) = 1, 'busca por username');

-- anônimo não lê nada
select pg_temp.as_user(null);
select pg_temp.expect_error($$select count(*) from profiles$$, 'anônimo bloqueado');

-- exclusão de conta transfere posse
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select delete_my_account();
reset role;
select pg_temp.check(not exists(select 1 from profiles where username='rafa'), 'conta excluída');
select pg_temp.check((select count(*) from group_members where role='owner') = 1, 'posse transferida');
\echo TODOS OS TESTES PASSARAM
