# Qualité de l'air dans la métropole lilloise : ce qui baisse vraiment, une fois la météo retirée

[![CI](https://github.com/valentinratigniet-byte/projet-27-qualite-air-mel/actions/workflows/ci.yml/badge.svg)](https://github.com/valentinratigniet-byte/projet-27-qualite-air-mel/actions/workflows/ci.yml)
![Python 3.12](https://img.shields.io/badge/Python-3.12-3776AB) ![DuckDB](https://img.shields.io/badge/DuckDB-1.5-FFF000) ![dbt](https://img.shields.io/badge/dbt-1.12-FF694B) ![R 4.5](https://img.shields.io/badge/R-4.5-276DC3) ![Licence MIT](https://img.shields.io/badge/licence-MIT-555)

**Livrable : [note d'analyse de 3 pages (PDF)](note/note.pdf)** · données ouvertes, 2021-2026

Une concentration de dioxyde d'azote qui baisse peut traduire une politique efficace… ou simplement une année
pluvieuse. Ce projet sépare les deux : il mesure la tendance de la pollution à Lille **à météo égale**, avec la
méthode de normalisation météo utilisée en surveillance de la qualité de l'air, et en tire une note courte pour
la décision publique.

## Contexte et question

Les concentrations dépendent autant du temps qu'il fait que de ce qui est émis : le vent disperse, la pluie
lessive, une inversion de température piège les polluants au sol. Comparer deux années brutes, ou juger une
mesure comme la zone à faibles émissions (ZFE) sur la série brute, mène facilement à de fausses conclusions.

**Question : une fois l'effet de la météo retiré, l'air de la métropole lilloise s'améliore-t-il, et de combien ?**
Sous-questions : trafic contre fond, épisodes de pollution, point d'étape sur la ZFE (en vigueur le 01/01/2025).

## Méthodologie : la démarche, étape par étape

**1. Choisir des séries comparables avant de calculer quoi que ce soit.** Le réseau de stations a changé depuis
2021 (3 fermetures, 2 ouvertures). Une moyenne « métropole » aurait mélangé l'évolution de la pollution et celle du
réseau. J'ai donc retenu les stations qui couvrent toute la période, une par une : Roubaix Serres (trafic : NO₂,
PM2.5, PM10) et Halluin stade (fond : NO₂). Tourcoing Houpline (fond, depuis 2023) sert de contrôle.

**2. Préparer une table horaire unique.** Chaque mesure valide est jointe à la météo de Lille-Lesquin de la même
heure (tout est en UTC, vérifié sur les jours de changement d'heure) et au calendrier. Le modèle dbt
`fct_mesures_meteo` porte cette jointure ; 12 tests vérifient l'unicité de la mesure horaire, la présence de la météo, des valeurs plausibles et les catégories attendues.

**3. Apprendre ce que la météo explique.** Pour chaque série, une forêt aléatoire (`rmweather`, 300 arbres) prédit
la concentration horaire à partir du vent (vitesse, direction), de la température, de l'humidité, de la pression,
de l'heure, du jour de la semaine, du jour de l'année et d'un compteur de temps. Le modèle est jugé sur 20 % des
heures qu'il n'a jamais vues : R² de 0,77 à 0,85. Le vent arrive en tête pour le NO₂, signe que le modèle capte
bien la dispersion et pas seulement la saisonnalité.

**4. Retirer la météo.** On garde chaque heure telle quelle (date, heure, tendance), mais on lui attribue 100 fois
une météo tirée au hasard dans l'historique, puis on fait la moyenne des 100 prédictions. Ce qui reste, c'est la
concentration qu'on aurait observée avec une météo « moyenne » : la série normalisée.

**5. Mesurer la tendance de façon robuste.** Sur les moyennes mensuelles, brutes puis normalisées, une pente de
Theil-Sen désaisonnalisée (`openair`) donne l'évolution en % par an. Theil-Sen est une médiane de pentes, peu
sensible à un mois exceptionnel. L'écart entre la tendance brute et la tendance normalisée mesure ce qui ne venait
que de la météo. C'est ainsi que la « hausse » de +15 % des PM2.5 en 2025 se révèle n'être que le contrecoup d'une
année 2024 très pluvieuse.

**6. Tester la ZFE sans conclure trop vite.** Une régression segmentée sur le NO₂ normalisé de la station trafic
cherche une rupture de niveau ou de pente au 01/01/2025. La tendance d'avant est prolongée et comparée à ce qui a
été mesuré : écart de +0,02 µg/m³. Moins de deux ans de recul : c'est un point d'étape, pas une évaluation.

**7. Écrire pour un décideur.** Les résultats sont restitués dans une note de 3 pages, avec ses limites et ce
qu'il faudrait publier pour une vraie évaluation. Chaque chiffre de la note est recalculé à chaque rendu (R Markdown).

**Ce que j'ai écarté et pourquoi :** une moyenne de toutes les stations (biais de réseau), une comparaison brute
d'une année sur l'autre (biais météo), un modèle linéaire simple (le vent et la température jouent de façon non
linéaire et en interaction).

## Résultats

![NO2 et particules : mesure brute contre normalisée](analyse/figures/brute_vs_normalisee.png)

| Constat | Chiffre |
|---|---|
| NO₂, station trafic de Roubaix, à météo égale | **−3,3 % par an** (25,0 → 21,4 µg/m³ de 2021 à 2025) |
| NO₂, station de fond d'Halluin, à météo égale | **−3,6 % par an** : même rythme, la baisse n'est pas propre à un axe |
| PM2.5 / PM10 à Roubaix, à météo égale | **−3,9 % / −3,5 % par an** (p < 0,001) |
| PM2.5 à Roubaix, 2024 → 2025 | **+15 % en brut, −2 % à météo égale** : 2024, la plus pluvieuse de la période (844 mm contre 578), était exceptionnellement favorable |
| Jours de dépassement du seuil d'information PM10 tombant en mars | **58 %** (particules secondaires du printemps) ; 1 seul jour au seuil d'alerte ; aucun en 2024 ; jamais pour le NO₂ |
| ZFE : NO₂ trafic 2025-2026 par rapport à la tendance d'avant prolongée | **+0,02 µg/m³** : aucun effet net mesurable à ce stade (point d'étape, pas une évaluation) |
| Qualité des modèles (R² sur des heures jamais vues) | **77 % à 85 %** selon la série |

La note se termine par ce qui permettrait une vraie évaluation : publier en données ouvertes l'historique des
procédures préfectorales, maintenir des stations stables dans Lille, croiser avec les comptages routiers et le parc
Crit'Air.

## Données

| Source | Contenu | Statut |
|---|---|---|
| LCSQA, [concentrations de polluants réglementés, temps réel](https://www.data.gouv.fr/datasets/5b98b648634f415309d52a50/) (base nationale Geod'air) | moyennes horaires par station, un CSV par jour, 2021 → aujourd'hui | **réelles**, valeurs « temps réel » avant validation définitive |
| Météo-France, [données climatologiques de base horaires](https://www.data.gouv.fr/datasets/6569b4473bedf2e7abad3b72/) | température, vent, humidité, pression, pluie à Lille-Lesquin | **réelles** |

Licence Ouverte 2.0, aucune clé ni compte nécessaire. Les mesures de la zone sont produites par l'association agréée
de surveillance de la qualité de l'air des Hauts-de-France et diffusées par le LCSQA.

**Le réseau de stations change dans le temps** (3 des 7 stations de la zone ont fermé et 2 ont ouvert depuis
2021) : seules Roubaix Serres (trafic) et Halluin stade (fond, NO₂) couvrent toute la période. Les tendances sont
donc calculées **station par station**, jamais en moyenne « métropole », pour ne pas confondre l'entrée d'une
station dans le réseau avec une évolution de la pollution.

## Architecture

```
data.gouv (CSV LCSQA, 1 fichier par jour, 13 Mo) ──┐   ingestion/ingest.py : lu en mémoire, filtré sur la région,
Météo-France (CSV horaire du Nord) ────────────────┘   incrémental (journal des jours chargés), aucun fichier brut stocké
                                                    ▼
                                    DuckDB  data/air.duckdb (8,2 M mesures, 123 Mo)
                                                    ▼
             dbt : staging dédoublonné → fct_mesures_meteo (mesure valide × météo × calendrier)
                   dim_stations · mart_couverture · mart_depassements · 12 tests
                                                    ▼
             R : rmweather (forêt aléatoire, 300 arbres, 100 tirages de météo), Theil-Sen (openair)
                                                    ▼
             note/note.Rmd → HTML → PDF (Chrome headless, sans LaTeX)
```

## Choix vérifiés dans les données

- **Fuseau horaire** : les heures LCSQA sont en UTC (24 heures les jours de changement d'heure, pic de trafic à
  7 h UTC soit 8 h locale en hiver), comme la météo : jointure directe.
- **Validité** : `1` valide, `-1` invalide, `4` valide pour l'ozone uniquement (méthode de référence différente,
  apparue en 2025 ; 100 % des codes 4 sont de l'O₃).
- **Doublons** : 11 328 doublons de clé dans les fichiers journaliers, dont 8 avec des valeurs différentes ; la
  mesure valide est retenue.
- **Valeurs légèrement négatives** (jusqu'à −3 µg/m³) : bruit d'analyseur autour de zéro, validé par le producteur,
  conservé.
- **Effet de bord** : le dernier mois, incomplet, est écarté des tendances.

## Limites

Données temps réel avant validation définitive ; une seule station météo, sans rayonnement ni hauteur de couche de
mélange ; la normalisation retire la météo, pas les autres facteurs (une tendance n'est pas une causalité) ; aucune
liste ouverte des procédures préfectorales en Hauts-de-France, donc pas d'évaluation des mesures d'urgence ; moins
de deux ans de recul sur la ZFE.

## Lancer

```bash
pip install pandas duckdb dbt-duckdb
python ingestion/ingest.py test            # parseur
python ingestion/ingest.py air             # 2021 → hier, ~2 150 jours, incrémental
python ingestion/ingest.py meteo
cd dbt && dbt build --profiles-dir . && cd ..
Rscript analyse/normalisation.R            # paquets : rmweather, ranger, openair, duckdb, dplyr, ggplot2
Rscript note/rendre.R                      # note/note.html et note/note.pdf
```

Référence méthode : Grange, S. K. et Carslaw, D. C. (2019), *Using meteorological normalisation to detect
interventions in air quality time series*, Science of the Total Environment.

## Stack

Python (pandas) · DuckDB · dbt-duckdb · R (rmweather, ranger, openair, ggplot2, R Markdown) · GitHub Actions
