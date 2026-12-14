-- =====================================================================
-- FARRA — Migração 10: horário de término e encerramento automático
-- Toda farra nova diz até que horas vai. Passou do horário, ela encerra
-- sozinha: o banco recusa registros novos e marca a farra como encerrada.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
alter table public.events add column if not exists ends_at timestamptz;
alter table public.events drop constraint if exists events_ends_at_check;
alter table public.events add constraint events_ends_at_check
  check (ends_at is null or (ends_at > starts_at and ends_at <= starts_at + interval '24 hours'));
create index if not exists events_ends_at_idx on public.events(ends_at) where status = 'active';

-- Encerra todas as farras que já passaram do horário. Só mexe em farras vencidas,
-- então qualquer pessoa logada pode chamar (o app chama ao abrir a farra).
create or replace function public.close_expired_events()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update events
     set status = 'ended', ended_at = greatest(ends_at, starts_at)
   where status = 'active' and ends_at is not null and ends_at <= now();
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.close_expired_events() from anon, public;
grant execute on function public.close_expired_events() to authenticated;

-- Depois do horário ninguém registra mais nada, mesmo antes da farra ser marcada como encerrada
create or replace function public.activities_event_open()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from events where id = new.event_id and ends_at is not null and ends_at <= now()) then
    raise exception 'FARRA: esta farra já acabou (passou do horário de término)' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke execute on function public.activities_event_open() from anon, public;
drop trigger if exists activities_event_open on public.activities;
create trigger activities_event_open before insert on public.activities
  for each row execute function public.activities_event_open();

-- Relógio do banco: a cada minuto encerra as farras vencidas (se o pg_cron existir).
-- Sem pg_cron o app continua encerrando sozinho quando alguém abre a farra ou o início.
do $$
begin
  create extension if not exists pg_cron;
  perform cron.schedule('farra-encerrar-no-horario', '* * * * *', 'select public.close_expired_events()');
exception when others then
  raise notice 'pg_cron indisponível (%). O app encerra a farra quando alguém abrir.', sqlerrm;
end $$;

-- liberação para o app (projetos novos do Supabase exigem)
grant select, insert, update, delete on all tables in schema public to authenticated;
