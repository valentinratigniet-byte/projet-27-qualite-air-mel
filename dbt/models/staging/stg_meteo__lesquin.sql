select
    heure_utc,
    t      as temperature_c,
    ff     as vent_ms,
    dd     as vent_direction_deg,
    u      as humidite_pct,
    pstat  as pression_hpa,
    rr1    as pluie_mm,
    n      as nebulosite_octas
from {{ source('raw', 'raw_meteo') }}
