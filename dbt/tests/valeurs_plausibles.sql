-- Bornes larges : bruit d'analyseur toléré sous zéro, et aucune concentration horaire au-delà de 1000 µg/m³.
select * from {{ ref('fct_mesures_meteo') }}
where valeur < -15 or valeur > 1000
