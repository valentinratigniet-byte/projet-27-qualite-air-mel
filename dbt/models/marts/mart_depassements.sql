-- Jours de dépassement CONSTATÉ des seuils réglementaires, par station de la zone de Lille.
-- Ce ne sont pas les procédures préfectorales (déclenchées aussi sur prévision et sur critères de surface /
-- population), aucune liste ouverte n'existant pour les Hauts-de-France.
-- Seuils : PM10 moyenne journalière > 50 (information) / > 80 (alerte), avec au moins 18 heures valides ;
--          NO2 horaire > 200 / > 400 ; O3 horaire > 180 / > 240 (µg/m³).
with lille as (
    select code_site, nom_site, polluant, heure_utc, valeur
    from {{ ref('stg_lcsqa__mesures') }}
    where zas ilike '%lille%'
      and (validite = 1 or (polluant = 'O3' and validite = 4))   -- 4 = valide, ozone uniquement
      and polluant in ('PM10', 'NO2', 'O3')
),
journalier as (
    select
        code_site, any_value(nom_site) as nom_site, polluant, heure_utc::date as jour,
        count(*) as heures,
        case when polluant = 'PM10' then avg(valeur) else max(valeur) end as indicateur
    from lille
    group by code_site, polluant, heure_utc::date
)
select
    *,
    case
        when polluant = 'PM10' and heures >= 18 and indicateur > 80 then 'alerte'
        when polluant = 'PM10' and heures >= 18 and indicateur > 50 then 'information'
        when polluant = 'NO2' and indicateur > 400 then 'alerte'
        when polluant = 'NO2' and indicateur > 200 then 'information'
        when polluant = 'O3' and indicateur > 240 then 'alerte'
        when polluant = 'O3' and indicateur > 180 then 'information'
    end as niveau
from journalier
where (polluant = 'PM10' and heures >= 18 and indicateur > 50)
   or (polluant = 'NO2' and indicateur > 200)
   or (polluant = 'O3' and indicateur > 180)
