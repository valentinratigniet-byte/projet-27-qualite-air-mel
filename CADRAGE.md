# Projet 27 : qualité de l'air dans la métropole lilloise

> Cadrage du 17/11/2026. Étape 0 (disponibilité des données) faite, résultats ci-dessous.

## Question

**Une fois l'effet de la météo retiré, l'air de la métropole lilloise s'améliore-t-il, et de combien ?**

Une concentration qui baisse peut refléter une baisse des émissions ou simplement une année venteuse. La normalisation météo (*deweathering*) sépare les deux : un modèle apprend la concentration à partir de la météo et du calendrier, puis on recalcule la série en faisant tourner des météos tirées au hasard. Ce qui reste est la tendance attribuable aux émissions.

Sous-questions :

| # | Question | Méthode | Statut |
|---|---|---|---|
| Q1 | Tendance du NO₂ et des PM2.5 entre 2021 et 2026, brute puis normalisée | Forêt aléatoire + rééchantillonnage météo (`rmweather`, Grange et Carslaw 2019) | Faisable |
| Q2 | Écart entre stations trafic et stations de fond | Même méthode, comparaison des tendances par type de station | Faisable |
| Q3 | Les épisodes de pollution : combien, quand, quel polluant | Épisodes **constatés** reconstruits à partir des seuils réglementaires | Faisable |
| Q4 | Effet des procédures préfectorales (abaissement des vitesses…) | Étude d'événements sur les jours de procédure | **Bloqué** : pas de liste ouverte des procédures (voir ci-dessous) |
| Q5 | ZFE de la MEL (en vigueur depuis le 01/01/2025) : rupture visible ? | Série interrompue sur la série normalisée | Point d'étape seulement : moins de 2 ans de recul, statut national incertain |

Livrable principal : **une note de 4 pages** (3 graphiques, 1 encadré méthode, 1 encadré limites), puis le code reproductible.

## Étape 0 : données vérifiées le 17/11/2026

### Concentrations horaires (LCSQA / Geod'air, data.gouv.fr)

- Jeu : « Données temps réel de mesure des concentrations de polluants atmosphériques réglementés » (LCSQA).
- Fichiers : un CSV par jour, `files.data.gouv.fr/ineris/lcsqa/concentrations-de-polluants-atmospheriques-reglementes/temps-reel/AAAA/FR_E2_AAAA-MM-JJ.csv`, **de 2021 à aujourd'hui** (environ 50 000 lignes et 13 Mo par jour, France entière).
- 2017-2020 : seulement en XML horaire (dossier `old/`). Écarté pour la V1 ; de toute façon 2020 est perturbé par les confinements.
- Pièges vus :
  - le format change selon l'année (guillemets jusqu'en 2023, puis non) : lecture avec `sep=";"` et `encoding="utf-8-sig"` ;
  - colonne `validité` : `1` valide, `-1` invalide, `4` = valide **ozone uniquement** (méthode de référence différente, apparaît en 2025 ; vérifié : 100 % des codes 4 sont de l'O₃). Pour NO₂ et particules, on garde `validité = 1` ;
  - les valeurs « temps réel » ne sont pas toutes les valeurs validées définitives.

**Le réseau lillois change dans le temps.** Stations de la zone « ZAG LILLE » trouvées sur 4 jours témoins :

| Station | Influence | Polluants | 2021 | 2023 | 2025 | 2026 |
|---|---|---|:-:|:-:|:-:|:-:|
| Roubaix Serres | Trafic | NO₂, PM10, PM2.5 | ✓ | ✓ | ✓ | ✓ |
| Halluin stade | Fond périurbain | NO₂ | ✓ | ✓ | ✓ | ✓ |
| Lille Fives | Fond urbain | NO₂, PM10, PM2.5 | ✓ | — | — | — |
| Lille Leeds | Trafic | NO₂, PM2.5 | ✓ | ✓ | — | — |
| Marcq CTM | Fond | PM10 | ✓ | ✓ | — | — |
| Tourcoing Houpline | Fond urbain | NO₂, PM10, PM2.5 | — | ✓ | ✓ | ✓ |
| Wattignies | Fond périurbain | NO₂, PM10, PM2.5 | — | — | ✓ | ✓ |

Conséquence : seules **Roubaix Serres** (trafic) et **Halluin stade** (fond, NO₂) couvrent toute la période. Les autres servent de contrôle sur leur fenêtre. Une tendance « métropole » ne doit **jamais** mélanger des stations qui entrent et sortent du réseau : on modélise station par station. 
**Couverture réelle mesurée après ingestion** (17/11/2026, 2 146 jours chargés du 01/01/2021 au 16/11/2026, 8,2 millions de lignes Hauts-de-France, base de 123 Mo) — part d'heures valides entre la première et la dernière mesure :

| Station | Influence | NO₂ | PM10 | PM2.5 | Période |
|---|---|---|---|---|---|
| Roubaix Serres | Trafic | 95,8 % | 86,0 % | 89,5 % | 2021 → 2026 |
| Halluin stade | Fond | 87,8 % | — | — | 2021 → 2026 |
| Lille Leeds | Trafic | 92,5 % | — | 76,1 % | 2021 → janv. 2024 |
| Lille Fives | Fond | 83,8 % | 95,4 % | 78,6 % | 2021 → janv. 2022 |
| Marcq CTM | Fond | — | 70,2 % | — | 2021 → déc. 2024 |
| Tourcoing Houpline | Fond | 91,1 % | 96,7 % | 96,7 % | janv. 2023 → 2026 |
| Wattignies | Fond | 96,3 % | 98,9 % | 98,9 % | déc. 2024 → 2026 |

Séries retenues pour la tendance longue : **Roubaix Serres (NO₂, PM10, PM2.5)** et **Halluin stade (NO₂)**. Tourcoing Houpline (près de 4 ans) sert de contrôle de fond pour les particules.

### Météo horaire (Météo-France, data.gouv.fr)

- Jeu : « Données climatologiques de base - horaires », fichiers par département : `H_59_previous-2020-2024.csv.gz` et `H_59_latest-2025-2026.csv.gz`.
- Station retenue : **Lille-Lesquin (59343001)**, données jusqu'au jour même.
- Complétude 2025-2026 : température, vent (force et direction), humidité, pression ≥ 99 % ; pluie 99 % ; nébulosité 52 % ; **rayonnement absent** (sera remplacé par l'heure et le jour de l'année).

### Épisodes et procédures préfectorales

- **Aucun jeu ouvert pour les Hauts-de-France** trouvé sur data.gouv.fr (le seul jeu « procédures préfectorales » est celui d'une autre région).
- Pistes : l'API nationale Atmo Data (compte gratuit nécessaire) ; les recueils des actes de la préfecture du Nord ; une demande directe à l'association régionale.
- En attendant : Q3 reconstruit les épisodes **constatés** à partir des seuils (PM10 en moyenne journalière > 50 µg/m³ pour l'information, > 80 pour l'alerte ; NO₂ horaire > 200 / 400 µg/m³). Ce ne sont pas les procédures déclenchées (qui reposent aussi sur la prévision) : la note le dira.

### Outils

- R 4.5.1 installé (hors PATH : `C:\Program Files\R\R-4.5.1\bin\Rscript.exe`). Paquets à installer : `rmweather`, `ranger`, `openair`, `duckdb`, `DBI`, `dplyr`, `ggplot2`. `rmarkdown`, `knitr`, `testthat` sont présents.
- Quarto absent : la note sera en **R Markdown → PDF**, comme le projet 23.
- Python 3.12 + DuckDB + dbt (venv du projet 10) pour l'ingestion et le nettoyage.

## Architecture

```
data.gouv (CSV LCSQA, 1 fichier / jour) ──┐
                                          ├─► ingestion/ (Python, incrémental, ne garde que la zone de Lille)
Météo-France (CSV horaire, Nord) ─────────┘        │
                                                   ▼
                                           DuckDB  data/air.duckdb
                                                   │
                                   dbt : staging → horaire station × polluant validé → jointure météo
                                         tests : unicité (station, polluant, heure), valeurs ≥ 0, couverture
                                                   │
                                                   ▼
                                    analyse/ (R) : rmweather par station × polluant
                                                   │
                                                   ▼
                                    note/ (R Markdown) : note de 4 pages en PDF
```

## Étapes

1. **Ingestion** : télécharger 2021-2026, filtrer la zone de Lille, charger dans DuckDB ; mesurer la couverture réelle par station.
2. **dbt** : modèles et tests ; table finale « une ligne par station, polluant et heure, avec la météo ».
3. **Modélisation** : `rmweather` par station et polluant ; validation hors échantillon (R², erreur) ; série normalisée.
4. **Épisodes constatés** et point d'étape ZFE.
5. **Note de 4 pages**, puis README vitrine, CI, publication.

## Limites assumées dès le départ

- Peu de stations, réseau qui change : conclusions **par station**, pas « pour la métropole ».
- Données temps réel, pas les valeurs validées définitives.
- La normalisation météo retire l'effet de la météo, pas celui des autres facteurs (trafic, chauffage, épisodes importés). Une tendance n'est pas une causalité.
- ZFE : moins de 2 ans de recul et un statut national incertain ; la note présente un point d'étape, pas une évaluation.
