select
  anno_riferimento,
  tipo_strumento,
  categoria_merceologica,
  count(*) as n_prodotti,
  count(distinct codice_cpv) as n_cpv_distinti,
  count(distinct identificativo_lotto) as n_lotti_distinti
from clean_input
group by anno_riferimento, tipo_strumento, categoria_merceologica
order by anno_riferimento, n_prodotti desc
