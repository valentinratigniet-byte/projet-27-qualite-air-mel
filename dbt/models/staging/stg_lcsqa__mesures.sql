-- Une ligne par station × polluant × heure.
-- Les fichiers journaliers contiennent ~11 000 doublons exacts de clé (8 avec des valeurs différentes) :
-- on garde la mesure valide en priorité.
-- Les heures sont en UTC : 24 heures les jours de changement d'heure, pic de trafic à 7 h UTC (8 h locale) en hiver.
select
    code_site,
    nom_site,
    influence,
    implantation,
    zas,
    polluant,
    debut as heure_utc,
    valeur,
    validite,
    validite = 1 as est_valide   -- 4 = valide ozone uniquement (méthode différente), -1 = invalide
from {{ source('raw', 'raw_lcsqa') }}
where type_valeur = 'moyenne horaire validée'
qualify row_number() over (
    partition by code_site, polluant, debut
    order by validite = 1 desc, fichier_jour desc, valeur
) = 1
