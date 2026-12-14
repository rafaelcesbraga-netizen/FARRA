-- FARRA: cria o perfil de quem tem conta (auth.users) mas ficou sem perfil.
-- Pode rodar quantas vezes quiser. Quem for corrigido completa o cadastro
-- (data de nascimento etc.) na tela "Complete seu perfil" ao entrar.
do $$
declare
  u record;
  v_base text;
  v_username text;
  i int;
begin
  for u in
    select au.id, au.email, coalesce(au.raw_user_meta_data, '{}'::jsonb) as meta
    from auth.users au
    where not exists (select 1 from public.profiles p where p.id = au.id)
  loop
    v_username := lower(nullif(trim(u.meta->>'username'), ''));
    if v_username is null or v_username !~ '^[a-z0-9_.]{3,20}$'
       or exists (select 1 from public.profiles where username = v_username) then
      v_base := regexp_replace(lower(split_part(coalesce(u.email, 'farrista'), '@', 1)), '[^a-z0-9_.]', '', 'g');
      if length(v_base) < 3 then v_base := 'farrista'; end if;
      v_base := substr(v_base, 1, 14);
      v_username := v_base;
      i := 0;
      while exists (select 1 from public.profiles where username = v_username) and i < 20 loop
        i := i + 1;
        v_username := v_base || (floor(random() * 90000) + 10000)::int::text;
      end loop;
    end if;

    insert into public.profiles(id, username, first_name, last_name, onboarded)
    values (u.id, v_username,
            left(coalesce(nullif(u.meta->>'first_name', ''), ''), 40),
            left(coalesce(nullif(u.meta->>'last_name', ''), ''), 60),
            false)
    on conflict (id) do nothing;
    insert into public.user_preferences(user_id) values (u.id) on conflict do nothing;
    insert into public.privacy_settings(user_id) values (u.id) on conflict do nothing;
    raise notice 'Perfil criado: % (@%)', u.email, v_username;
  end loop;
end $$;

-- Confere: deve mostrar 0
select count(*) as contas_sem_perfil
from auth.users au
where not exists (select 1 from public.profiles p where p.id = au.id);
