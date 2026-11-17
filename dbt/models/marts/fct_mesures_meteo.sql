-- Table d'entrée de la modélisation : une mesure valide (NO2, PM10, PM2.5) de la zone de Lille par heure,
-- avec la météo de Lille-Lesquin à la même heure et les variables de calendrier.
select
    m.code_site,
    s.nom_site,
    s.influence,
    m.polluant,
    m.heure_utc,
    m.valeur,
    w.temperature_c,
    w.vent_ms,
    w.vent_direction_deg,
    w.humidite_pct,
    w.pression_hpa,
    w.pluie_mm,
    hour(m.heure_utc)       as heure,
    isodow(m.heure_utc)     as jour_semaine,
    dayofyear(m.heure_utc)  as jour_annee,
    epoch(m.heure_utc)      as date_unix
from {{ ref('stg_lcsqa__mesures') }} m
join {{ ref('dim_stations') }} s using (code_site)
left join {{ ref('stg_meteo__lesquin') }} w using (heure_utc)
where m.est_valide and m.polluant in ('NO2', 'PM10', 'PM2.5')
