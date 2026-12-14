-- =====================================================================
-- FARRA — Migração 3: segurança (Row Level Security)
-- Tudo é privado por padrão. Ninguém sem login lê nada.
-- Pontos, atividades e confirmações só mudam pelas funções da migração 2.
-- =====================================================================

-- Ninguém anônimo acessa tabelas do app
revoke all on all tables in schema public from anon;
revoke execute on all functions in schema public from anon, public;
grant execute on all functions in schema public to authenticated;
-- função interna: só o servidor pode criar notificações
revoke execute on function public.notify(uuid, text, jsonb) from authenticated;
-- a tela de cadastro (ainda sem login) verifica se o nome de usuário está livre
grant execute on function public.username_available(text) to anon;

alter table public.profiles               enable row level security;
alter table public.friendships            enable row level security;
alter table public.groups                 enable row level security;
alter table public.group_members          enable row level security;
alter table public.group_invites          enable row level security;
alter table public.events                 enable row level security;
alter table public.event_participants     enable row level security;
alter table public.event_rules            enable row level security;
alter table public.activities             enable row level security;
alter table public.activity_confirmations enable row level security;
alter table public.score_transactions     enable row level security;
alter table public.photos                 enable row level security;
alter table public.photo_likes            enable row level security;
alter table public.comments               enable row level security;
alter table public.notifications          enable row level security;
alter table public.achievements           enable row level security;
alter table public.user_achievements      enable row level security;
alter table public.user_preferences       enable row level security;
alter table public.privacy_settings       enable row level security;
alter table public.reports                enable row level security;
alter table public.audit_logs             enable row level security;

-- ---------- profiles ----------
create policy "perfil: ver o próprio, amigos e quem divide grupo" on public.profiles
  for select to authenticated using (
    id = auth.uid()
    or ((public.shares_group_with(id) or public.is_friend(id))
        and not public.is_blocked_between(auth.uid(), id)));
create policy "perfil: editar o próprio" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
-- inserção só pelo gatilho de cadastro; exclusão só por delete_my_account()

-- ---------- friendships ----------
create policy "amizade: ver as minhas" on public.friendships
  for select to authenticated using (auth.uid() in (requester_id, addressee_id));
create policy "amizade: pedir ou bloquear" on public.friendships
  for insert to authenticated with check (requester_id = auth.uid() and status in ('pending','blocked'));
create policy "amizade: aceitar (destinatário) ou bloquear (quem pediu)" on public.friendships
  for update to authenticated
  using (auth.uid() in (requester_id, addressee_id))
  with check ((addressee_id = auth.uid() and status = 'accepted')
           or (requester_id = auth.uid() and status = 'blocked'));
create policy "amizade: desfazer" on public.friendships
  for delete to authenticated using (auth.uid() in (requester_id, addressee_id));

-- ---------- groups ----------
create policy "grupo: membros veem" on public.groups
  for select to authenticated using (public.is_group_member(id));
create policy "grupo: qualquer usuário cria" on public.groups
  for insert to authenticated with check (auth.uid() is not null);
create policy "grupo: admins editam" on public.groups
  for update to authenticated using (public.is_group_admin(id)) with check (public.is_group_admin(id));
create policy "grupo: dono exclui" on public.groups
  for delete to authenticated using (exists (select 1 from public.group_members
    where group_id = id and user_id = auth.uid() and role = 'owner'));

-- ---------- group_members ----------
create policy "membros: membros veem a lista" on public.group_members
  for select to authenticated using (public.is_group_member(group_id));
create policy "membros: admins adicionam" on public.group_members
  for insert to authenticated with check (public.is_group_admin(group_id) and role <> 'owner');
create policy "membros: admins mudam papel" on public.group_members
  for update to authenticated using (public.is_group_admin(group_id)) with check (public.is_group_admin(group_id));
create policy "membros: sair ou admin remove" on public.group_members
  for delete to authenticated using (user_id = auth.uid() or (public.is_group_admin(group_id) and role <> 'owner'));

-- ---------- group_invites ----------
create policy "convites: admins e convidado veem" on public.group_invites
  for select to authenticated using (public.is_group_admin(group_id) or invited_user_id = auth.uid());
create policy "convites: admins criam" on public.group_invites
  for insert to authenticated with check (public.is_group_admin(group_id));
create policy "convites: admins revogam" on public.group_invites
  for update to authenticated using (public.is_group_admin(group_id)) with check (public.is_group_admin(group_id));
create policy "convites: admins apagam" on public.group_invites
  for delete to authenticated using (public.is_group_admin(group_id));

-- ---------- events ----------
create policy "farras: membros do grupo veem" on public.events
  for select to authenticated using (public.is_group_member(group_id));
create policy "farras: membros criam" on public.events
  for insert to authenticated with check (public.is_group_member(group_id));
create policy "farras: criador ou admin edita/encerra" on public.events
  for update to authenticated
  using (created_by = auth.uid() or public.is_group_admin(group_id))
  with check (created_by = auth.uid() or public.is_group_admin(group_id));
create policy "farras: admin exclui" on public.events
  for delete to authenticated using (public.is_group_admin(group_id));

-- ---------- event_participants ----------
create policy "participantes: membros veem" on public.event_participants
  for select to authenticated using (public.can_view_event(event_id));
create policy "participantes: entrar ou ser adicionado por quem está na farra" on public.event_participants
  for insert to authenticated with check (
    public.can_view_event(event_id) and (user_id = auth.uid() or public.is_event_participant(event_id)));
create policy "participantes: sair ou admin remove" on public.event_participants
  for delete to authenticated using (
    user_id = auth.uid()
    or public.is_group_admin((select group_id from public.events where id = event_id)));

-- ---------- event_rules ----------
create policy "regras: membros veem" on public.event_rules
  for select to authenticated using (public.can_view_event(event_id));
create policy "regras: participantes criam atividade personalizada" on public.event_rules
  for insert to authenticated with check (public.is_event_participant(event_id));
-- alterar pontos de regra só via admin_update_event_rule()

-- ---------- activities ----------
create policy "atividades: membros veem (privadas só o dono)" on public.activities
  for select to authenticated using (
    public.can_view_event(event_id) and (is_private = false or user_id = auth.uid()));
-- inserção/alteração só por log_activity / confirm_activity / undo_activity / resolve_activity

-- ---------- activity_confirmations ----------
create policy "confirmações: membros veem" on public.activity_confirmations
  for select to authenticated using (
    public.can_view_event((select event_id from public.activities where id = activity_id)));

-- ---------- score_transactions ----------
create policy "pontos: membros do grupo veem" on public.score_transactions
  for select to authenticated using (public.is_group_member(group_id));
-- sem políticas de escrita: o app não consegue mexer nos pontos

-- ---------- photos ----------
create policy "fotos: membros veem" on public.photos
  for select to authenticated using (public.can_view_event(event_id));
create policy "fotos: participantes enviam" on public.photos
  for insert to authenticated with check (uploader_id = auth.uid() and public.is_event_participant(event_id));
create policy "fotos: autor edita legenda" on public.photos
  for update to authenticated using (uploader_id = auth.uid()) with check (uploader_id = auth.uid());
create policy "fotos: autor ou admin apaga" on public.photos
  for delete to authenticated using (
    uploader_id = auth.uid()
    or public.is_group_admin((select group_id from public.events where id = event_id)));

create policy "curtidas: membros veem" on public.photo_likes
  for select to authenticated using (
    public.can_view_event((select event_id from public.photos where id = photo_id)));
create policy "curtidas: curtir" on public.photo_likes
  for insert to authenticated with check (
    user_id = auth.uid() and public.can_view_event((select event_id from public.photos where id = photo_id)));
create policy "curtidas: descurtir" on public.photo_likes
  for delete to authenticated using (user_id = auth.uid());

-- ---------- comments ----------
create policy "comentários: membros veem" on public.comments
  for select to authenticated using (public.can_view_event(event_id));
create policy "comentários: membros comentam" on public.comments
  for insert to authenticated with check (author_id = auth.uid() and public.can_view_event(event_id));
create policy "comentários: autor ou admin apaga" on public.comments
  for delete to authenticated using (
    author_id = auth.uid()
    or public.is_group_admin((select group_id from public.events where id = event_id)));

-- ---------- notifications ----------
create policy "notificações: só as minhas" on public.notifications
  for select to authenticated using (user_id = auth.uid());
create policy "notificações: marcar como lida" on public.notifications
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "notificações: apagar" on public.notifications
  for delete to authenticated using (user_id = auth.uid());

-- ---------- achievements ----------
create policy "conquistas: catálogo visível" on public.achievements
  for select to authenticated using (true);
create policy "conquistas do usuário: próprias e de quem divide grupo" on public.user_achievements
  for select to authenticated using (user_id = auth.uid() or public.shares_group_with(user_id));

-- ---------- user_preferences / privacy_settings ----------
create policy "preferências: só as minhas" on public.user_preferences
  for select to authenticated using (user_id = auth.uid());
create policy "preferências: editar as minhas" on public.user_preferences
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "privacidade: só a minha" on public.privacy_settings
  for select to authenticated using (user_id = auth.uid());
create policy "privacidade: editar a minha" on public.privacy_settings
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- reports ----------
create policy "denúncias: criar" on public.reports
  for insert to authenticated with check (reporter_id = auth.uid() and status = 'open');
create policy "denúncias: ver as minhas" on public.reports
  for select to authenticated using (reporter_id = auth.uid());

-- ---------- audit_logs ----------
create policy "auditoria: membros do grupo veem" on public.audit_logs
  for select to authenticated using (group_id is not null and public.is_group_member(group_id));
