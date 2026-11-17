# Normalisation météo (rmweather, Grange et Carslaw 2019) et tendances 2021-2026.
# Entrée : table dbt fct_mesures_meteo (data/air.duckdb). Sorties : analyse/resultats/*.csv et analyse/figures/*.png.
# Lancer depuis la racine du projet : Rscript analyse/normalisation.R

suppressPackageStartupMessages({
  library(DBI); library(duckdb); library(dplyr); library(rmweather); library(openair); library(ggplot2)
})
set.seed(27)

SERIES <- tibble::tribble(
  ~nom_site,            ~polluant,
  "Roubaix Serres",     "NO2",     # trafic, 2021-2026
  "Halluin stade",      "NO2",     # fond, 2021-2026
  "Roubaix Serres",     "PM2.5",
  "Roubaix Serres",     "PM10",
  "Tourcoing Houpline", "PM2.5",   # fond, contrôle 2023-2026
  "Tourcoing Houpline", "NO2"
)
VARIABLES <- c("ws", "wd", "air_temp", "rh", "atmospheric_pressure", "date_unix", "day_julian", "weekday", "hour")
N_TREES <- 300
N_SAMPLES <- 100

dir.create("analyse/resultats", showWarnings = FALSE, recursive = TRUE)
dir.create("analyse/figures", showWarnings = FALSE, recursive = TRUE)

con <- dbConnect(duckdb(), "data/air.duckdb", read_only = TRUE)
mesures <- dbGetQuery(con, "
  select nom_site, influence, polluant, heure_utc as date, valeur as value,
         temperature_c as air_temp, humidite_pct as rh, vent_direction_deg as wd, vent_ms as ws,
         pression_hpa as atmospheric_pressure
  from fct_mesures_meteo")
dbDisconnect(con, shutdown = TRUE)
attr(mesures$date, "tzone") <- "UTC"

stats <- list(); normalises <- list(); importances <- list()

for (i in seq_len(nrow(SERIES))) {
  s <- SERIES[i, ]
  cle <- paste(s$nom_site, s$polluant)
  t0 <- Sys.time()
  df <- mesures |> filter(nom_site == s$nom_site, polluant == s$polluant) |>
    select(date, value, air_temp, rh, wd, ws, atmospheric_pressure) |>
    rmw_prepare_data(na.rm = TRUE)

  res <- rmw_do_all(df, variables = VARIABLES, n_trees = N_TREES, n_samples = N_SAMPLES, verbose = FALSE)

  # Qualité du modèle sur le jeu de test (20 % des heures, jamais vues à l'entraînement)
  test <- rmw_predict_the_test_set(res$model, df)
  r2 <- cor(test$value, test$value_predict)^2
  stats[[cle]] <- tibble(serie = cle, influence = unique(mesures$influence[mesures$nom_site == s$nom_site]),
                         heures = nrow(df), r2_test = round(r2, 3),
                         rmse_test = round(sqrt(mean((test$value - test$value_predict)^2)), 2),
                         r2_oob = round(res$model$r.squared, 3))
  importances[[cle]] <- rmw_model_importance(res$model) |> mutate(serie = cle)

  # Série brute et série normalisée, en moyennes journalières
  brute <- df |> group_by(date = as.Date(date)) |> summarise(brute = mean(value), .groups = "drop")
  norm <- res$normalised |> group_by(date = as.Date(date)) |>
    summarise(normalisee = mean(value_predict), .groups = "drop")
  normalises[[cle]] <- full_join(brute, norm, by = "date") |> mutate(serie = cle, polluant = s$polluant)

  message(sprintf("%-26s %6d h  R2 test %.2f  (%.1f min)", cle, nrow(df), r2,
                  as.numeric(difftime(Sys.time(), t0, units = "mins"))))
}

stats <- bind_rows(stats); journalier <- bind_rows(normalises); importances <- bind_rows(importances)
write.csv(stats, "analyse/resultats/stats_modeles.csv", row.names = FALSE)
write.csv(journalier, "analyse/resultats/normalise_journalier.csv", row.names = FALSE)
write.csv(importances, "analyse/resultats/importance_variables.csv", row.names = FALSE)

# Moyennes annuelles brutes et normalisées (années complètes ou presque : couverture contrôlée dans dbt)
annuel <- journalier |> mutate(annee = as.integer(format(date, "%Y"))) |>
  group_by(serie, annee) |>
  summarise(jours = sum(!is.na(brute)), brute = round(mean(brute, na.rm = TRUE), 1),
            normalisee = round(mean(normalisee, na.rm = TRUE), 1), .groups = "drop")
write.csv(annuel, "analyse/resultats/moyennes_annuelles.csv", row.names = FALSE)

# Tendance de Theil-Sen (pente robuste, désaisonnalisée) sur les moyennes mensuelles brutes et normalisées
tendance <- function(d, col) {
  ts <- TheilSen(d |> select(date, all_of(col)) |> mutate(date = as.POSIXct(date, tz = "UTC")),
                 pollutant = col, avg.time = "month", deseason = TRUE, plot = FALSE, silent = TRUE)
  r <- ts$data$res2[1, ]
  tibble(mesure = col, pente_par_an = round(r$slope, 2), ic_bas = round(r$lower, 2), ic_haut = round(r$upper, 2),
         pente_pct_an = round(r$slope.percent, 1), p_value = signif(r$p, 2))
}
tendances <- journalier |> group_by(serie) |> group_modify(~ bind_rows(tendance(.x, "brute"), tendance(.x, "normalisee"))) |>
  ungroup()
write.csv(tendances, "analyse/resultats/tendances_theilsen.csv", row.names = FALSE)

# Figure : moyennes mensuelles, brute contre normalisée
mensuel <- journalier |> group_by(serie, mois = as.Date(format(date, "%Y-%m-01"))) |>
  summarise(Brute = mean(brute, na.rm = TRUE), `Normalisée météo` = mean(normalisee, na.rm = TRUE), .groups = "drop") |>
  tidyr::pivot_longer(c(Brute, `Normalisée météo`), names_to = "serie_type", values_to = "valeur")
g <- ggplot(mensuel, aes(mois, valeur, colour = serie_type)) + geom_line(linewidth = 0.6) +
  facet_wrap(~serie, scales = "free_y", ncol = 2) +
  scale_colour_manual(values = c("Brute" = "#9AA9AD", "Normalisée météo" = "#137A8B")) +
  labs(x = NULL, y = "µg/m³ (moyenne mensuelle)", colour = NULL,
       caption = "Sources : LCSQA / Geod'air (mesures), Météo-France (Lille-Lesquin). Normalisation : rmweather.") +
  theme_minimal(base_size = 11) + theme(legend.position = "top")
ggsave("analyse/figures/brute_vs_normalisee.png", g, width = 10, height = 8, dpi = 150)

print(stats); print(tendances)
