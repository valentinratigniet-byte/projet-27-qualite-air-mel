"""Ingestion incrémentale : mesures horaires LCSQA (Hauts-de-France) + météo horaire Lille-Lesquin -> DuckDB.

Usage :
    python ingestion/ingest.py air [--debut 2021-01-01] [--fin AAAA-MM-JJ]
    python ingestion/ingest.py meteo
    python ingestion/ingest.py test

Les fichiers LCSQA (un CSV par jour, ~13 Mo, France entière) sont lus en mémoire,
filtrés sur la région et jamais écrits sur disque. Un jour déjà chargé n'est pas relu.
"""
import io
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import date, timedelta
from pathlib import Path

import duckdb
import pandas as pd

RACINE = Path(__file__).resolve().parents[1]
BASE = RACINE / "data" / "air.duckdb"
URL_LCSQA = ("https://files.data.gouv.fr/ineris/lcsqa/concentrations-de-polluants-atmospheriques-reglementes/"
             "temps-reel/{a}/FR_E2_{j}.csv")
URL_METEO = "https://meteofrance.s3.sbg.io.cloud.ovh.net/data/synchro_ftp/BASE/HOR/H_59_{p}.csv.gz"
PERIODES_METEO = ["previous-2020-2024", "latest-2025-2026"]
POSTE_LESQUIN = "59343001"
POLLUANTS = {"NO2", "NO", "NOX as NO2", "PM10", "PM2.5", "O3"}

COLONNES = {  # nom LCSQA -> nom en base
    "Date de début": "debut", "Organisme": "organisme", "code zas": "code_zas", "Zas": "zas",
    "code site": "code_site", "nom site": "nom_site", "type d'implantation": "implantation",
    "Polluant": "polluant", "type d'influence": "influence", "type de valeur": "type_valeur",
    "valeur": "valeur", "valeur brute": "valeur_brute", "unité de mesure": "unite",
    "code qualité": "code_qualite", "validité": "validite",
}


def lire_jour(texte: str) -> pd.DataFrame:
    """Parse un CSV journalier LCSQA (avec ou sans guillemets selon l'année) et garde les Hauts-de-France."""
    df = pd.read_csv(io.StringIO(texte), sep=";", dtype=str)
    df = df[df["Organisme"].str.contains("HAUTS", case=False, na=False) & df["Polluant"].isin(POLLUANTS)]
    df = df[list(COLONNES)].rename(columns=COLONNES)
    df["debut"] = pd.to_datetime(df["debut"], format="%Y/%m/%d %H:%M:%S")
    for c in ("valeur", "valeur_brute"):
        df[c] = pd.to_numeric(df[c], errors="coerce")
    df["validite"] = pd.to_numeric(df["validite"], errors="coerce").astype("Int64")
    return df


def telecharger(url: str) -> bytes:
    with urllib.request.urlopen(url, timeout=120) as r:  # suit la redirection 302 de files.data.gouv.fr
        return r.read()


def charger_jour(j: date):
    try:
        texte = telecharger(URL_LCSQA.format(a=j.year, j=j.isoformat())).decode("utf-8-sig")
    except urllib.error.HTTPError as e:
        return j, None, f"HTTP {e.code}"
    df = lire_jour(texte)
    df.insert(0, "fichier_jour", j)
    return j, df, None


def air(debut: date, fin: date, workers: int = 8):
    con = duckdb.connect(str(BASE))
    con.execute("""create table if not exists raw_lcsqa (
        fichier_jour date, debut timestamp, organisme varchar, code_zas varchar, zas varchar, code_site varchar,
        nom_site varchar, implantation varchar, polluant varchar, influence varchar, type_valeur varchar,
        valeur double, valeur_brute double, unite varchar, code_qualite varchar, validite integer)""")
    con.execute("create table if not exists ingestion_journal (jour date primary key, lignes integer, statut varchar)")
    deja = {r[0] for r in con.execute("select jour from ingestion_journal where statut = 'ok'").fetchall()}
    jours = [debut + timedelta(d) for d in range((fin - debut).days + 1)]
    a_faire = [j for j in jours if j not in deja]
    print(f"{len(a_faire)} jours à charger ({len(deja)} déjà en base)")
    fait = 0
    with ThreadPoolExecutor(workers) as pool:
        futurs = [pool.submit(charger_jour, j) for j in a_faire]
        for f in as_completed(futurs):
            try:
                j, df, err = f.result()
            except Exception as e:  # réseau : on journalise et on continue, le jour sera retenté au prochain lancement
                print("erreur", e)
                continue
            if err:
                con.execute("insert or replace into ingestion_journal values (?, 0, ?)", [j, err])
            else:
                con.register("lot", df)
                con.execute("delete from raw_lcsqa where fichier_jour = ?", [j])
                con.execute("insert into raw_lcsqa select * from lot")
                con.unregister("lot")
                con.execute("insert or replace into ingestion_journal values (?, ?, 'ok')", [j, len(df)])
            fait += 1
            if fait % 50 == 0:
                print(f"  {fait}/{len(a_faire)}", flush=True)
    print(con.execute("select statut, count(*), sum(lignes) from ingestion_journal group by 1").fetchall())
    con.close()


def meteo():
    con = duckdb.connect(str(BASE))
    morceaux = []
    for p in PERIODES_METEO:
        df = pd.read_csv(io.BytesIO(telecharger(URL_METEO.format(p=p))), sep=";", dtype=str, compression="gzip")
        morceaux.append(df[df["NUM_POSTE"] == POSTE_LESQUIN])
    df = pd.concat(morceaux)
    garder = ["NUM_POSTE", "AAAAMMJJHH", "T", "FF", "DD", "U", "PSTAT", "RR1", "N"]
    df = df[garder].rename(columns=str.lower)
    df["heure_utc"] = pd.to_datetime(df.pop("aaaammjjhh"), format="%Y%m%d%H")
    for c in ["t", "ff", "dd", "u", "pstat", "rr1", "n"]:
        df[c] = pd.to_numeric(df[c], errors="coerce")
    con.execute("create or replace table raw_meteo as select * from df")
    print(con.execute("select count(*), min(heure_utc), max(heure_utc) from raw_meteo").fetchall())
    con.close()


def test():
    entete = ";".join(f'"{c}"' for c in ["Date de début", "Date de fin", "Organisme", "code zas", "Zas", "code site",
                                         "nom site", "type d'implantation", "Polluant", "type d'influence",
                                         "discriminant", "Réglementaire", "type d'évaluation", "procédure de mesure",
                                         "type de valeur", "valeur", "valeur brute", "unité de mesure",
                                         "taux de saisie", "couverture temporelle", "couverture de données",
                                         "code qualité", "validité"])
    hdf = "2025/03/10 00:00:00;2025/03/10 01:00:00;ATMO HAUTS DE FRANCE;FR32ZAG02;ZAG LILLE;FR11026;Halluin stade;Périurbaine;NO2;Fond;;Oui;mesures fixes;x;moyenne horaire validée;16.3;16.25;µg-m3;;;;A;1"
    autre = hdf.replace("ATMO HAUTS DE FRANCE", "ATMO GRAND EST")
    so2 = hdf.replace(";NO2;", ";SO2;")
    guillemets = ";".join(f'"{v}"' if v else "" for v in hdf.split(";"))  # format 2021-2023
    for ligne in (hdf, guillemets):
        df = lire_jour("\n".join([entete, ligne, autre, so2]))
        assert len(df) == 1, df
        assert df.iloc[0]["valeur"] == 16.3 and df.iloc[0]["validite"] == 1
        assert df.iloc[0]["debut"] == pd.Timestamp("2025-03-10 00:00")
    print("test ok")


if __name__ == "__main__":
    BASE.parent.mkdir(exist_ok=True)
    cmd = sys.argv[1] if len(sys.argv) > 1 else "test"
    args = dict(zip(sys.argv[2::2], sys.argv[3::2]))
    if cmd == "air":
        air(date.fromisoformat(args.get("--debut", "2021-01-01")),
            date.fromisoformat(args.get("--fin", (date.today() - timedelta(1)).isoformat())))
    elif cmd == "meteo":
        meteo()
    else:
        test()
