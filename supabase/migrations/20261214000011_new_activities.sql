-- =====================================================================
-- FARRA — Migração 11: novas atividades
-- Saem: "Memória" e "Situação negativa" (não valiam pontos).
-- Entram (pontos já com o multiplicador 10x): Final feliz +70 (precisa de um
-- amigo confirmar), Fechar a festa +5, Dar PT −50, Perder celular, chave ou carteira −40.
-- Vale para os grupos que já existem e para as farras ao vivo agora.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
create or replace function public.default_scoring_rules()
returns jsonb language sql immutable as $$
  select '[
    {"activity_key":"chegar","label":"Chegar em alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":1},
    {"activity_key":"fora","label":"Tomar um fora","base_points":-2,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":2},
    {"activity_key":"beijo","label":"Beijar alguém","base_points":5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":3},
    {"activity_key":"selinho","label":"Selinho","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":4},
    {"activity_key":"momento_especial","label":"Momento especial","base_points":10,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":5},
    {"activity_key":"final_feliz","label":"Final feliz","base_points":7,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":6},
    {"activity_key":"fechar_festa","label":"Fechar a festa","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":7},
    {"activity_key":"dar_pt","label":"Dar PT","base_points":-5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":8},
    {"activity_key":"perder_coisa","label":"Perder celular, chave ou carteira","base_points":-4,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":9},
    {"activity_key":"drink","label":"Drink","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":true,"sort_order":10},
    {"activity_key":"shot","label":"Shot","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":true,"sort_order":11},
    {"activity_key":"passar_mal","label":"Passar mal","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":false,"sort_order":12}
  ]'::jsonb
$$;

-- Correção: a regra "personalizada precisa de confirmação" só vale quando um membro
-- cria uma atividade pelo app. Antes ela também pegava as atividades padrão quando
-- quem começava a farra não era admin (aí tudo ficava "aguardando confirmação").
create or replace function public.event_rules_before_insert()
returns trigger language plpgsql as $$
begin
  if current_user = 'authenticated'
     and not public.is_group_admin((select group_id from events where id = new.event_id)) then
    new.is_custom := true;
    new.requires_confirmation := true;   -- personalizadas criadas por membros precisam de confirmação
    if abs(new.base_points) > 10 then
      raise exception 'FARRA: pontuação personalizada deve ficar entre -10 e +10' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;

-- conserta as farras ao vivo que pegaram esse problema
update public.event_rules er
   set is_custom = false,
       requires_confirmation = (d.r->>'requires_confirmation')::boolean
  from public.events e, jsonb_array_elements(public.default_scoring_rules()) d(r)
 where e.id = er.event_id and e.status = 'active'
   and d.r->>'activity_key' = er.activity_key and d.r->>'label' = er.label and er.is_custom;

-- Grupos que já existem: tira as duas antigas, põe as novas (sem duplicar) e reordena
update public.groups g
   set scoring_rules = (
     select coalesce(jsonb_agg(r order by coalesce((r->>'sort_order')::int, 99)), '[]'::jsonb)
     from (
       select case when d.r is not null then jsonb_set(x, '{sort_order}', d.r->'sort_order') else x end as r
       from jsonb_array_elements(g.scoring_rules) x
       left join jsonb_array_elements(public.default_scoring_rules()) d(r) on d.r->>'activity_key' = x->>'activity_key'
       where x->>'activity_key' not in ('memoria', 'situacao_negativa')
       union all
       select d.r
       from jsonb_array_elements(public.default_scoring_rules()) d(r)
       where d.r->>'activity_key' in ('final_feliz', 'fechar_festa', 'dar_pt', 'perder_coisa')
         and not exists (select 1 from jsonb_array_elements(g.scoring_rules) x where x->>'activity_key' = d.r->>'activity_key')
     ) s(r)
   )
 where g.scoring_rules @> '[{"activity_key":"memoria"}]'
    or g.scoring_rules @> '[{"activity_key":"situacao_negativa"}]'
    or not g.scoring_rules @> '[{"activity_key":"dar_pt"}]';

-- Farras ao vivo: ganham as novas atividades
insert into public.event_rules(event_id, activity_key, label, base_points, requires_confirmation, is_private, adults_only, is_custom, sort_order)
select e.id, d.r->>'activity_key', d.r->>'label', (d.r->>'base_points')::numeric,
       (d.r->>'requires_confirmation')::boolean, (d.r->>'is_private')::boolean, (d.r->>'adults_only')::boolean,
       false, (d.r->>'sort_order')::int
  from public.events e
  cross join jsonb_array_elements(public.default_scoring_rules()) d(r)
 where e.status = 'active'
   and d.r->>'activity_key' in ('final_feliz', 'fechar_festa', 'dar_pt', 'perder_coisa')
on conflict (event_id, activity_key) do nothing;

-- ... e perdem as duas antigas, se ninguém registrou nelas (registros antigos ficam guardados)
delete from public.event_rules er
 using public.events e
 where e.id = er.event_id and e.status = 'active'
   and er.activity_key in ('memoria', 'situacao_negativa') and er.label in ('Memória', 'Situação negativa')
   and not exists (select 1 from public.activities a where a.rule_id = er.id);

-- reordena os botões das farras ao vivo
update public.event_rules er
   set sort_order = (d.r->>'sort_order')::int
  from public.events e, jsonb_array_elements(public.default_scoring_rules()) d(r)
 where e.id = er.event_id and e.status = 'active' and not er.is_custom
   and d.r->>'activity_key' = er.activity_key;
