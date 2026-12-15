-- =====================================================================
-- FARRA — Migração 15: notificações no celular (push)
-- Cada aviso novo (tabela notifications) também vira uma notificação no
-- celular de quem ativou. O banco chama o servidor do app (Vercel), que envia.
-- Pode rodar quantas vezes quiser. No final aparece a SENHA DO PUSH:
-- copie e cole na Vercel como PUSH_SECRET (veja o LEIAME).
-- =====================================================================
do $$
begin
  create extension if not exists pg_net;
exception when others then
  raise notice 'pg_net indisponível (%): as notificações no celular ficam desligadas', sqlerrm;
end $$;

-- Celulares/navegadores que ativaram as notificações
create table if not exists public.push_subscriptions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles(id) on delete cascade,
  endpoint    text not null unique check (endpoint like 'https://%'),
  p256dh      text not null,
  auth        text not null,
  user_agent  text,
  created_at  timestamptz not null default now()
);
create index if not exists push_subscriptions_user_idx on public.push_subscriptions(user_id);
alter table public.push_subscriptions enable row level security;
drop policy if exists "push: ver as minhas" on public.push_subscriptions;
drop policy if exists "push: cadastrar as minhas" on public.push_subscriptions;
drop policy if exists "push: apagar as minhas" on public.push_subscriptions;
create policy "push: ver as minhas" on public.push_subscriptions for select to authenticated using (user_id = auth.uid());
create policy "push: cadastrar as minhas" on public.push_subscriptions for insert to authenticated with check (user_id = auth.uid());
create policy "push: apagar as minhas" on public.push_subscriptions for delete to authenticated using (user_id = auth.uid());
grant select, insert, delete on public.push_subscriptions to authenticated;
revoke all on public.push_subscriptions from anon;

-- Configuração interna: endereço do servidor e senha compartilhada. Ninguém do app lê.
create table if not exists public.push_config (
  id      int primary key default 1 check (id = 1),
  url     text not null,
  secret  text not null
);
alter table public.push_config enable row level security; -- sem políticas = ninguém do app acessa
revoke all on public.push_config from anon, authenticated;
insert into public.push_config(id, url, secret)
values (1, 'https://farra-omega.vercel.app/api/push', encode(gen_random_bytes(24), 'hex'))
on conflict (id) do nothing;

-- A cada aviso novo, pede ao servidor para mandar o push (não trava nada se falhar)
create or replace function public.notifications_push()
returns trigger language plpgsql security definer set search_path = public as $$
declare cfg push_config; subs jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('endpoint', s.endpoint, 'keys', jsonb_build_object('p256dh', s.p256dh, 'auth', s.auth))), '[]'::jsonb)
    into subs from push_subscriptions s where s.user_id = new.user_id;
  if subs = '[]'::jsonb then return new; end if;
  select * into cfg from push_config where id = 1;
  if not found then return new; end if;
  perform net.http_post(
    url := cfg.url,
    body := jsonb_build_object('secret', cfg.secret,
              'notification', jsonb_build_object('id', new.id, 'type', new.type, 'payload', new.payload),
              'subscriptions', subs),
    headers := '{"Content-Type": "application/json"}'::jsonb,
    timeout_milliseconds := 5000);
  return new;
exception when others then
  return new; -- push é extra: o aviso dentro do app continua funcionando
end $$;
revoke execute on function public.notifications_push() from anon, public;
drop trigger if exists notifications_push on public.notifications;
create trigger notifications_push after insert on public.notifications
  for each row execute function public.notifications_push();

-- O servidor avisa quais celulares não existem mais (desinstalou, trocou de aparelho)
create or replace function public.remove_dead_push_subscriptions(p_secret text, p_endpoints text[])
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if p_secret is null or p_secret <> (select secret from push_config where id = 1) then
    raise exception 'FARRA: não autorizado' using errcode = '42501';
  end if;
  delete from push_subscriptions where endpoint = any(p_endpoints);
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.remove_dead_push_subscriptions(text, text[]) from public, authenticated;
grant execute on function public.remove_dead_push_subscriptions(text, text[]) to anon;

-- Mostra a senha para colar na Vercel (PUSH_SECRET)
select secret as "PUSH_SECRET (copie e cole na Vercel)" from public.push_config where id = 1;
