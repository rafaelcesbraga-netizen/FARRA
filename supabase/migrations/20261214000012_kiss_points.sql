-- =====================================================================
-- FARRA — Migração 12: "Beijar alguém" passa a valer +30 (base 3 × 10)
-- Vale para farras novas, para os grupos que já existem e para as farras ao vivo.
-- Beijos já registrados continuam com os pontos que valiam na hora.
-- Pode rodar quantas vezes quiser.
-- =====================================================================
create or replace function public.default_scoring_rules()
returns jsonb language sql immutable as $$
  select '[
    {"activity_key":"chegar","label":"Chegar em alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":1},
    {"activity_key":"fora","label":"Tomar um fora","base_points":-2,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":2},
    {"activity_key":"beijo","label":"Beijar alguém","base_points":3,"requires_confirmation":false,"is_private":false,"adults_only":false,"sort_order":3},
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

-- grupos que já existem (só se ainda estiver no valor antigo, para não desfazer ajuste do grupo)
update public.groups g
   set scoring_rules = (
     select jsonb_agg(case when x->>'activity_key' = 'beijo' and (x->>'base_points')::numeric = 5
                           then jsonb_set(x, '{base_points}', '3') else x end order by o)
     from jsonb_array_elements(g.scoring_rules) with ordinality t(x, o))
 where g.scoring_rules @> '[{"activity_key":"beijo","base_points":5}]';

-- farras ao vivo
update public.event_rules er
   set base_points = 3
  from public.events e
 where e.id = er.event_id and e.status = 'active'
   and er.activity_key = 'beijo' and er.base_points = 5;
