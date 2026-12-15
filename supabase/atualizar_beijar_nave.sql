-- =====================================================================
-- FARRA — Migração 17: "Momento especial" vira "Beijar nave" (+60)
-- e entra "Ficar de casal" (−30). Vale para farras novas, grupos que já
-- existem e farras ao vivo. Registros antigos mantêm os pontos da hora.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
create or replace function public.default_scoring_rules()
returns jsonb language sql immutable as $$
  select '[
    {"activity_key":"chegar","label":"Chegar em alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":1},
    {"activity_key":"fora","label":"Tomar um fora","base_points":-2,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":2},
    {"activity_key":"beijo","label":"Beijar alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":3},
    {"activity_key":"selinho","label":"Selinho","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":4},
    {"activity_key":"momento_especial","label":"Beijar nave","base_points":6,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":5},
    {"activity_key":"final_feliz","label":"Final feliz","base_points":7,"requires_confirmation":true,"is_private":false,"adults_only":false,"sort_order":6},
    {"activity_key":"fechar_festa","label":"Fechar a festa","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":7},
    {"activity_key":"dar_pt","label":"Dar PT","base_points":-5,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":8},
    {"activity_key":"perder_coisa","label":"Perder celular, chave ou carteira","base_points":-4,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":9},
    {"activity_key":"drink","label":"Bebida","base_points":0.5,"requires_confirmation":false,"is_private":false,"adults_only":true,"sort_order":10},
    {"activity_key":"shot","label":"Shot","base_points":1.5,"requires_confirmation":false,"is_private":false,"adults_only":true,"sort_order":11},
    {"activity_key":"passar_mal","label":"Passar mal","base_points":0,"requires_confirmation":false,"is_private":true,"adults_only":false,"sort_order":12},
    {"activity_key":"ficar_casal","label":"Ficar de casal","base_points":-3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":13}
  ]'::jsonb
$$;

-- grupos: renomeia (se ainda estiver no padrão antigo) e acrescenta "Ficar de casal"
update public.groups g
   set scoring_rules = (
     select jsonb_agg(case when x->>'activity_key' = 'momento_especial' and x->>'label' = 'Momento especial'
                           then x || '{"label":"Beijar nave","base_points":6}'::jsonb else x end order by o)
     from jsonb_array_elements(g.scoring_rules) with ordinality t(x, o))
 where g.scoring_rules @> '[{"activity_key":"momento_especial","label":"Momento especial"}]';

update public.groups g
   set scoring_rules = g.scoring_rules || '[{"activity_key":"ficar_casal","label":"Ficar de casal","base_points":-3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":13}]'::jsonb
 where not g.scoring_rules @> '[{"activity_key":"ficar_casal"}]';

-- farras ao vivo
update public.event_rules er
   set label = 'Beijar nave', base_points = 6
  from public.events e
 where e.id = er.event_id and e.status = 'active'
   and er.activity_key = 'momento_especial' and er.label = 'Momento especial';

insert into public.event_rules(event_id, activity_key, label, base_points, sort_order)
select e.id, 'ficar_casal', 'Ficar de casal', -3, 13
  from public.events e where e.status = 'active'
on conflict (event_id, activity_key) do nothing;
