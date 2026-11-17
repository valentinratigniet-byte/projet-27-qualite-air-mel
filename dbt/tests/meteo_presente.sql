-- La modélisation a besoin de la météo : moins de 2 % des mesures sans température ni vent.
select count(*) filter (where temperature_c is null or vent_ms is null) * 100.0 / count(*) as pct_sans_meteo
from {{ ref('fct_mesures_meteo') }}
having pct_sans_meteo > 2
