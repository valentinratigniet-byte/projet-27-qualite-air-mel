-- Stations de la zone de Lille et leur période de fonctionnement par polluant.
select
    code_site,
    any_value(nom_site)     as nom_site,
    any_value(influence)    as influence,
    any_value(implantation) as implantation,
    list(distinct polluant order by polluant) as polluants,
    min(heure_utc)::date    as premiere_mesure,
    max(heure_utc)::date    as derniere_mesure
from {{ ref('stg_lcsqa__mesures') }}
where zas ilike '%lille%' and polluant in ('NO2', 'PM10', 'PM2.5') and est_valide
group by code_site
