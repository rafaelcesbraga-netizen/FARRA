-- =====================================================================
-- FARRA — Migração 4: armazenamento de imagens, tempo real e conquistas
-- =====================================================================

-- ---------- Storage ----------
-- avatars: fotos de perfil e capas (leitura para usuários logados via URL pública com caminho aleatório)
-- group-media: foto e capa de grupos
-- event-photos: fotos das farras — PRIVADO, só membros do grupo, acesso por URL temporária
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('avatars', 'avatars', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('group-media', 'group-media', true, 5242880, array['image/jpeg','image/png','image/webp']),
  ('event-photos', 'event-photos', false, 15728640, array['image/jpeg','image/png','image/webp','image/heic'])
on conflict (id) do nothing;

-- avatars/<user_id>/arquivo
create policy "avatars: enviar na própria pasta" on storage.objects
  for insert to authenticated with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: atualizar na própria pasta" on storage.objects
  for update to authenticated using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: apagar na própria pasta" on storage.objects
  for delete to authenticated using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars: listar a própria pasta" on storage.objects
  for select to authenticated using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- group-media/<group_id>/arquivo
create policy "group-media: admins enviam" on storage.objects
  for insert to authenticated with check (bucket_id = 'group-media' and public.is_group_admin(((storage.foldername(name))[1])::uuid));
create policy "group-media: admins atualizam" on storage.objects
  for update to authenticated using (bucket_id = 'group-media' and public.is_group_admin(((storage.foldername(name))[1])::uuid));
create policy "group-media: admins apagam" on storage.objects
  for delete to authenticated using (bucket_id = 'group-media' and public.is_group_admin(((storage.foldername(name))[1])::uuid));

-- event-photos/<event_id>/<user_id>/arquivo
create policy "event-photos: membros veem" on storage.objects
  for select to authenticated using (bucket_id = 'event-photos' and public.can_view_event(((storage.foldername(name))[1])::uuid));
create policy "event-photos: participantes enviam na própria pasta" on storage.objects
  for insert to authenticated with check (
    bucket_id = 'event-photos'
    and public.is_event_participant(((storage.foldername(name))[1])::uuid)
    and (storage.foldername(name))[2] = auth.uid()::text);
create policy "event-photos: autor apaga" on storage.objects
  for delete to authenticated using (bucket_id = 'event-photos' and (storage.foldername(name))[2] = auth.uid()::text);

-- ---------- Realtime ----------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table
      public.activities, public.score_transactions, public.notifications,
      public.event_participants, public.events, public.photos, public.activity_confirmations;
  end if;
end $$;

-- ---------- Catálogo de conquistas ----------
insert into public.achievements(key, name, description, rarity, icon, sort_order) values
  ('estreante',        'Estreante',         'Participar da primeira farra',                 'comum',    'sparkles', 1),
  ('veterano',         'Veterano',          'Participar de 25 farras',                      'rara',     'medal',    2),
  ('lenda',            'Lenda',             'Participar de 100 farras',                     'lendaria', 'gem',      3),
  ('rei_da_noite',     'Rei da Noite',      'Vencer uma farra',                             'comum',    'crown',    4),
  ('tricampeao',       'Tricampeão',        'Vencer três farras consecutivas',              'epica',    'trophy',   5),
  ('dono_do_podio',    'Dono do Pódio',     'Subir ao pódio dez vezes',                     'rara',     'award',    6),
  ('fotografo_oficial','Fotógrafo Oficial', 'Compartilhar 50 fotos autorizadas',            'rara',     'camera',   7),
  ('organizador',      'Organizador',       'Criar dez eventos',                            'rara',     'calendar', 8),
  ('dupla_dinamica',   'Dupla Dinâmica',    'Participar de dez farras com o mesmo amigo',   'epica',    'users',    9),
  ('inesquecivel',     'Inesquecível',      'Registrar 100 memórias',                       'epica',    'heart',    10),
  ('rei_do_mes',       'Rei do Mês',        'Terminar o mês na primeira posição',           'epica',    'calendar-check', 11),
  ('hall_da_fama',     'Hall da Fama',      'Vencer o ranking anual',                       'lendaria', 'star',     12)
on conflict (key) do nothing;
