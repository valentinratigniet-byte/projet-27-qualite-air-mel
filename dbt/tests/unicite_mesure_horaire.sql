-- Une seule mesure par station, polluant et heure.
select code_site, polluant, heure_utc, count(*) as n
from {{ ref('fct_mesures_meteo') }}
group by all
having count(*) > 1
