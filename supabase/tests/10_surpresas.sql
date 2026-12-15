-- Testes: Shot/Bebida, desafios surpresa, ponto em dobro, "1 confirma, 2 negam"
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
create or replace function pg_temp.pts(e uuid, u text) returns numeric language sql as $$
  select coalesce((select points from public.event_ranking(e) where username = u), 0) $$;

insert into auth.users(id, email, raw_user_meta_data) values
 ('b1100000-0000-0000-0000-000000000001','b1@x.com','{"username":"ana","birth_date":"1995-01-01"}'),
 ('b1100000-0000-0000-0000-000000000002','b2@x.com','{"username":"beto","birth_date":"1995-01-01"}'),
 ('b1100000-0000-0000-0000-000000000003','b3@x.com','{"username":"caio","birth_date":"1995-01-01"}');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
insert into groups(id, name) values ('b1200000-0000-0000-0000-000000000001', 'Surpresas');
insert into group_invites(group_id, code) values ('b1200000-0000-0000-0000-000000000001', 'SURPRESAS');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000002'); select join_group_with_code('SURPRESAS');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000003'); select join_group_with_code('SURPRESAS');

-- ---------- Shot e Bebida ----------
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
insert into events(id, group_id, name, ends_at) values
 ('b1300000-0000-0000-0000-000000000001','b1200000-0000-0000-0000-000000000001','Curta', now() + interval '80 minutes');
select pg_temp.check((select base_points = 1.5 and not is_private and adults_only from event_rules
  where event_id='b1300000-0000-0000-0000-000000000001' and activity_key='shot'), 'Shot vale +15, aparece para todos e é +18');
select pg_temp.check((select label = 'Bebida' and base_points = 0.5 and not is_private from event_rules
  where event_id='b1300000-0000-0000-0000-000000000001' and activity_key='drink'), 'Bebida vale +5');
select log_activity('b1300000-0000-0000-0000-000000000001','shot', gen_random_uuid());
select log_activity('b1300000-0000-0000-0000-000000000001','drink', gen_random_uuid());
select pg_temp.check(pg_temp.pts('b1300000-0000-0000-0000-000000000001','ana') = 20, 'shot + bebida = +20');

-- ---------- farra curta (até 1h30) não tem surpresa ----------
select run_surprises('b1300000-0000-0000-0000-000000000001');
reset role;
select pg_temp.check(not exists (select 1 from event_surprises where event_id='b1300000-0000-0000-0000-000000000001'), 'farra de 1h20 não ganha surpresas');

-- ---------- farra de 4h: sorteio ----------
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
insert into events(id, group_id, name, ends_at) values
 ('b1300000-0000-0000-0000-000000000002','b1200000-0000-0000-0000-000000000001','Longa', now() + interval '4 hours');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000002');
insert into event_participants(event_id, user_id) values ('b1300000-0000-0000-0000-000000000002', auth.uid());
select pg_temp.as_user('b1100000-0000-0000-0000-000000000003');
insert into event_participants(event_id, user_id) values ('b1300000-0000-0000-0000-000000000002', auth.uid());
select run_surprises('b1300000-0000-0000-0000-000000000002');
select pg_temp.check((select count(*) from event_surprises) = 0, 'surpresas agendadas ficam escondidas (é surpresa)');
reset role;
select pg_temp.check((select count(*) from event_surprises where event_id='b1300000-0000-0000-0000-000000000002' and kind='challenge') = 2, '2 desafios por farra');
select pg_temp.check((select count(distinct challenge_key) from event_surprises where event_id='b1300000-0000-0000-0000-000000000002') = 2, 'desafios diferentes');
select pg_temp.check((select count(*) from event_surprises where event_id='b1300000-0000-0000-0000-000000000002' and kind='double') = 1, '1 ponto em dobro aleatório');
select pg_temp.check((select max(planned_at) - min(planned_at) >= interval '25 minutes' from event_surprises
  where event_id='b1300000-0000-0000-0000-000000000002' and kind='challenge'), 'desafios em momentos diferentes');
-- rodar de novo não sorteia outra vez
select run_surprises('b1300000-0000-0000-0000-000000000002');
select pg_temp.check((select count(*) from event_surprises where event_id='b1300000-0000-0000-0000-000000000002') = 3, 'não sorteia duas vezes');

-- trocamos o primeiro desafio por um conhecido e fazemos ele chegar na hora
update event_surprises set challenge_key = 'rodada', title = 'Pagar uma rodada para alguém do grupo', duration_s = 1200, planned_at = now() - interval '1 minute'
 where id = (select id from event_surprises where event_id='b1300000-0000-0000-0000-000000000002' and kind='challenge' order by planned_at limit 1);
update event_surprises set challenge_key = 'desconhecido', title = 'Tirar foto com um desconhecido'
 where event_id='b1300000-0000-0000-0000-000000000002' and kind='challenge' and challenge_key <> 'rodada';
update event_surprises set planned_at = now() + interval '2 hours' where event_id='b1300000-0000-0000-0000-000000000002' and kind='double';
select pg_temp.as_user('b1100000-0000-0000-0000-000000000002');
select run_surprises('b1300000-0000-0000-0000-000000000002');
select pg_temp.check((select status from event_surprises where challenge_key='rodada') = 'active', 'desafio entrou no ar');
select pg_temp.check((select deadline - started_at from event_surprises where challenge_key='rodada') = interval '20 minutes', 'dura 20 minutos');
select pg_temp.check((select count(*) from event_surprises) = 1, 'galera vê só o desafio que está no ar');
reset role;
select pg_temp.check((select count(*) from notifications where type='surprise.started' and payload->>'title' like 'Pagar uma rodada%' and (payload->>'points')::numeric = 40) = 3, 'todo mundo da farra foi avisado (+40)');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000002');
select pg_temp.expect_error($$select log_activity('b1300000-0000-0000-0000-000000000002','desafio_rodada', gen_random_uuid())$$, 'desafio não se registra pela grade');
select pg_temp.expect_error($$insert into event_rules(event_id, activity_key, label, base_points) values ('b1300000-0000-0000-0000-000000000002','desafio_x','x',1)$$, 'membro não cria atividade com nome de desafio');

-- Beto diz que cumpriu: o tempo pausa
select claim_surprise((select id from event_surprises where challenge_key='rodada'), 'b1400000-0000-0000-0000-000000000001');
select pg_temp.check((select status = 'paused' and deadline is null and remaining_s > 1100 from event_surprises where challenge_key='rodada'), 'tempo pausou esperando confirmação');
select pg_temp.expect_error($$select claim_surprise((select id from event_surprises where challenge_key='rodada'), gen_random_uuid())$$, 'não marca duas vezes');
-- Ana nega: com 3 pessoas, 1 negação não derruba
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000001'), 'rejected');
select pg_temp.check((select status from activities where client_id='b1400000-0000-0000-0000-000000000001') = 'pending', '1 negação não basta');
select pg_temp.check((select status from event_surprises where challenge_key='rodada') = 'paused', 'continua pausado');
select pg_temp.expect_error($$select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000001'), 'rejected')$$, 'a mesma pessoa não nega duas vezes');
-- Caio nega também: volta para o ar de onde parou
select pg_temp.as_user('b1100000-0000-0000-0000-000000000003');
select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000001'), 'rejected');
select pg_temp.check((select status from activities where client_id='b1400000-0000-0000-0000-000000000001') = 'rejected', '2 negações derrubam');
select pg_temp.check((select status = 'active' and remaining_s is null and deadline > now() + interval '18 minutes' from event_surprises where challenge_key='rodada'), 'desafio voltou e o tempo continua de onde parou');
-- Beto tenta de novo e Caio confirma: 1 confirmação basta e o desafio acaba
select pg_temp.as_user('b1100000-0000-0000-0000-000000000002');
select claim_surprise((select id from event_surprises where challenge_key='rodada'), 'b1400000-0000-0000-0000-000000000002');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select claim_surprise((select id from event_surprises where challenge_key='rodada'), 'b1400000-0000-0000-0000-000000000003');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000003');
select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000002'), 'confirmed');
select pg_temp.check((select status = 'won' and winner_id = 'b1100000-0000-0000-0000-000000000002' from event_surprises where challenge_key='rodada'), 'primeiro confirmado vence e o desafio acaba');
select pg_temp.check(pg_temp.pts('b1300000-0000-0000-0000-000000000002','beto') = 40, 'Beto ganhou +40');
select pg_temp.check((select status from activities where client_id='b1400000-0000-0000-0000-000000000003') = 'cancelled', 'quem marcou depois fica sem');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select pg_temp.expect_error($$select claim_surprise((select id from event_surprises where challenge_key='rodada'), gen_random_uuid())$$, 'desafio vencido não aceita mais');

-- ---------- foto do grupo inteiro: ponto para todo mundo ----------
reset role;
insert into event_surprises(id, event_id, kind, challenge_key, title, everyone, duration_s, planned_at)
values ('b1500000-0000-0000-0000-000000000001','b1300000-0000-0000-0000-000000000002','challenge','grupo','Foto do grupo inteiro junto', true, 1200, now() - interval '1 minute');
select run_surprises('b1300000-0000-0000-0000-000000000002');
select pg_temp.check((select status from event_surprises where id='b1500000-0000-0000-0000-000000000001') = 'active', 'segundo desafio no ar');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000003');
select claim_surprise('b1500000-0000-0000-0000-000000000001', 'b1400000-0000-0000-0000-000000000004');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000004'), 'confirmed');
select pg_temp.check(pg_temp.pts('b1300000-0000-0000-0000-000000000002','ana') = 20
                 and pg_temp.pts('b1300000-0000-0000-0000-000000000002','beto') = 60
                 and pg_temp.pts('b1300000-0000-0000-0000-000000000002','caio') = 20, 'foto do grupo: +20 para todos');
-- admin desfaz: tira de todo mundo
select undo_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000004'));
select pg_temp.check(pg_temp.pts('b1300000-0000-0000-0000-000000000002','ana') = 0
                 and pg_temp.pts('b1300000-0000-0000-0000-000000000002','beto') = 40, 'desfazer tira os pontos de todos');

-- ---------- ponto em dobro ----------
reset role;
update event_surprises set planned_at = now() - interval '1 minute' where event_id='b1300000-0000-0000-0000-000000000002' and kind='double';
select run_surprises('b1300000-0000-0000-0000-000000000002');
select pg_temp.check((select status = 'active' and deadline - started_at = interval '10 minutes' from event_surprises
  where event_id='b1300000-0000-0000-0000-000000000002' and kind='double'), 'ponto em dobro no ar por 10 minutos');
select pg_temp.check((select r.base_points > 0 and not r.is_private and not r.adults_only and r.activity_key not like 'desafio%'
  from event_surprises s join event_rules r on r.id = s.rule_id where s.event_id='b1300000-0000-0000-0000-000000000002' and s.kind='double'), 'dobro escolhe uma atividade positiva');
-- forçamos a atividade em dobro para "Beijar alguém" para checar a conta
update event_surprises set rule_id = (select id from event_rules where event_id='b1300000-0000-0000-0000-000000000002' and activity_key='beijo'), title='Beijar alguém'
 where event_id='b1300000-0000-0000-0000-000000000002' and kind='double';
select pg_temp.as_user('b1100000-0000-0000-0000-000000000003');
select log_activity('b1300000-0000-0000-0000-000000000002','beijo','b1400000-0000-0000-0000-000000000005');
select pg_temp.check((select status = 'pending' and bonus_multiplier = 2 from activities where client_id='b1400000-0000-0000-0000-000000000005'), 'em dobro precisa de confirmação');
select pg_temp.check((select status from event_surprises where event_id='b1300000-0000-0000-0000-000000000002' and kind='double') = 'paused', 'dobro pausa enquanto espera');
-- quem registra durante a pausa também ganha em dobro
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select log_activity('b1300000-0000-0000-0000-000000000002','beijo','b1400000-0000-0000-0000-000000000006');
select pg_temp.check((select bonus_multiplier from activities where client_id='b1400000-0000-0000-0000-000000000006') = 2, 'registro na pausa também vale dobro');
select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000005'), 'confirmed');
select pg_temp.check(pg_temp.pts('b1300000-0000-0000-0000-000000000002','caio') = 60, 'beijo em dobro = +60');
select pg_temp.check((select status from event_surprises where event_id='b1300000-0000-0000-0000-000000000002' and kind='double') = 'paused', 'ainda pausado: falta confirmar a Ana');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000002');
select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000006'), 'confirmed');
select pg_temp.check((select status from event_surprises where event_id='b1300000-0000-0000-0000-000000000002' and kind='double') = 'active', 'dobro volta a correr');
-- fora da atividade em dobro, tudo normal
select log_activity('b1300000-0000-0000-0000-000000000002','chegar', gen_random_uuid());
select pg_temp.check((select status = 'valid' and bonus_multiplier = 1 from activities a join event_rules r on r.id = a.rule_id
  where r.activity_key='chegar' and a.event_id='b1300000-0000-0000-0000-000000000002'), 'outras atividades seguem normais');
-- admin muda o valor do beijo: o dobro é recalculado certo
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select admin_update_event_rule((select id from event_rules where event_id='b1300000-0000-0000-0000-000000000002' and activity_key='beijo'), 4);
select pg_temp.check(pg_temp.pts('b1300000-0000-0000-0000-000000000002','caio') = 80, 'correção de pontos respeita o dobro');
-- confirmação depois do tempo acabar continua valendo
reset role;
update event_surprises set deadline = now() + interval '1 minute' where event_id='b1300000-0000-0000-0000-000000000002' and kind='double';
select pg_temp.as_user('b1100000-0000-0000-0000-000000000003');
select log_activity('b1300000-0000-0000-0000-000000000002','selinho','b1400000-0000-0000-0000-000000000009');
reset role;
update event_surprises set rule_id = (select id from event_rules where event_id='b1300000-0000-0000-0000-000000000002' and activity_key='selinho')
 where event_id='b1300000-0000-0000-0000-000000000002' and kind='double';
select pg_temp.as_user('b1100000-0000-0000-0000-000000000002');
select log_activity('b1300000-0000-0000-0000-000000000002','selinho','b1400000-0000-0000-0000-000000000007');
reset role;
update event_surprises set remaining_s = 0 where event_id='b1300000-0000-0000-0000-000000000002' and kind='double';
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000007'), 'confirmed');
select pg_temp.check((select status from activities where client_id='b1400000-0000-0000-0000-000000000007') = 'confirmed', 'confirmação vale mesmo depois do tempo');
select pg_temp.check((select status from event_surprises where event_id='b1300000-0000-0000-0000-000000000002' and kind='double') = 'expired', 'sem tempo restante, o dobro termina');

-- ---------- "1 confirma, 2 negam" vale para tudo; com 2 pessoas, 1 negação basta ----------
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
insert into events(id, group_id, name, ends_at) values
 ('b1300000-0000-0000-0000-000000000003','b1200000-0000-0000-0000-000000000001','Dupla', now() + interval '1 hour');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000002');
insert into event_participants(event_id, user_id) values ('b1300000-0000-0000-0000-000000000003', auth.uid());
select log_activity('b1300000-0000-0000-0000-000000000003','final_feliz','b1400000-0000-0000-0000-000000000008');
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select confirm_activity((select id from activities where client_id='b1400000-0000-0000-0000-000000000008'), 'rejected');
select pg_temp.check((select status from activities where client_id='b1400000-0000-0000-0000-000000000008') = 'rejected', 'só 2 na farra: 1 negação basta');
select pg_temp.check(not exists (select 1 from event_surprises where event_id='b1300000-0000-0000-0000-000000000003'), 'farra de 1h não tem surpresa');

-- ---------- farra parada: 30 min sem nada ganha um dobro extra ----------
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
insert into events(id, group_id, name, starts_at, ends_at) values
 ('b1300000-0000-0000-0000-000000000004','b1200000-0000-0000-0000-000000000001','Parada', now() - interval '40 minutes', now() + interval '3 hours');
select run_surprises('b1300000-0000-0000-0000-000000000004');
reset role;
select pg_temp.check((select count(*) from event_surprises where event_id='b1300000-0000-0000-0000-000000000004' and origin='quiet' and status='active') = 1, 'farra parada ganhou ponto em dobro');
select pg_temp.check((select count(*) from event_surprises where event_id='b1300000-0000-0000-0000-000000000004' and origin='random') = 3, 'e mantém os sorteados (2 desafios + 1 dobro)');
select pg_temp.check((select count(*) from notifications where type='double.started' and payload->>'event_id'='b1300000-0000-0000-0000-000000000004') >= 1, 'aviso de ponto em dobro');
select run_surprises('b1300000-0000-0000-0000-000000000004');
select pg_temp.check((select count(*) from event_surprises where event_id='b1300000-0000-0000-0000-000000000004' and origin='quiet') = 1, 'no máximo 1 dobro por farra parada');
-- desafios alternam: a farra nova não repete os da anterior
select pg_temp.check(not exists (
  select 1 from event_surprises a join event_surprises b on a.challenge_key = b.challenge_key
   where a.event_id='b1300000-0000-0000-0000-000000000004' and b.event_id='b1300000-0000-0000-0000-000000000002'), 'desafios alternam entre farras');

-- ---------- encerrar a farra ----------
update events set status = 'ended' where id = 'b1300000-0000-0000-0000-000000000004';
select pg_temp.check(not exists (select 1 from event_surprises where event_id='b1300000-0000-0000-0000-000000000004' and status in ('scheduled','active')), 'farra encerrada desliga as surpresas');
-- encurtar a farra para menos de 1h30 cancela o que estava agendado
update events set ends_at = starts_at + interval '80 minutes' where id = 'b1300000-0000-0000-0000-000000000002';
select run_surprises('b1300000-0000-0000-0000-000000000002');
select pg_temp.check(not exists (select 1 from event_surprises where event_id='b1300000-0000-0000-0000-000000000002' and status = 'scheduled'), 'farra encurtada perde as surpresas que faltavam');
-- helpers internos não ficam abertos ao app
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
select pg_temp.expect_error($$select settle_activity(gen_random_uuid(), true, null, 'x')$$, 'app não chama a função de pontos direto');
select pg_temp.expect_error($$select activate_surprise(gen_random_uuid())$$, 'app não liga surpresa na mão');
reset role;
\echo TODOS OS TESTES DE SURPRESAS PASSARAM

-- ---------- Beijar nave (+60) e Ficar de casal (−30) ----------
select pg_temp.as_user('b1100000-0000-0000-0000-000000000001');
insert into events(id, group_id, name, ends_at) values
 ('b1300000-0000-0000-0000-000000000005','b1200000-0000-0000-0000-000000000001','Nave', now() + interval '1 hour');
select pg_temp.check((select label = 'Beijar nave' and base_points = 6 and requires_confirmation from event_rules
  where event_id='b1300000-0000-0000-0000-000000000005' and activity_key='momento_especial'), 'Beijar nave vale +60 com confirmação');
select log_activity('b1300000-0000-0000-0000-000000000005','ficar_casal', gen_random_uuid());
select pg_temp.check(pg_temp.pts('b1300000-0000-0000-0000-000000000005','ana') = -30, 'Ficar de casal −30');
reset role;
\echo TODOS OS TESTES DE BEIJAR NAVE PASSARAM
