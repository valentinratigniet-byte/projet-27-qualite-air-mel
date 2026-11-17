-- Part des heures avec une mesure valide, par station, polluant et année.
with calendrier as (
    select year(h) as annee, count(*) as heures_annee
    from range(timestamp '2021-01-01', (select max(heure_utc) from {{ ref('fct_mesures_meteo') }}) + interval 1 hour,
               interval 1 hour) t(h)
    group by 1
)
select
    f.nom_site,
    f.influence,
    f.polluant,
    year(f.heure_utc) as annee,
    count(*) as heures_valides,
    round(100.0 * count(*) / any_value(c.heures_annee), 1) as couverture_pct
from {{ ref('fct_mesures_meteo') }} f
join calendrier c on c.annee = year(f.heure_utc)
group by all
