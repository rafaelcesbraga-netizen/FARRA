-- =====================================================================
-- FARRA — Migração 9: liberar as tabelas para o app (Data API)
-- Projetos novos do Supabase não liberam mais as tabelas automaticamente
-- para os usuários logados. Sem isto, o app recebe "permission denied"
-- (erro 42501) ao ler qualquer tabela, inclusive o próprio perfil.
-- A proteção de verdade continua sendo o RLS (migração 3): esta liberação
-- só deixa o app perguntar; as regras de cada tabela decidem o que ele vê.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public grant usage, select on sequences to authenticated;
-- quem não está logado continua sem acesso a nenhuma tabela
revoke all on all tables in schema public from anon;
