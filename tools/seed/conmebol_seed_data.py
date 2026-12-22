"""CONMEBOL club competitions, association access and frozen 2026 field.

This module is the South American counterpart to `uefa_seed_data`. It is data,
not code: `tools/seed/pl_snapshot.py` imports it once to build the shipped seed and
nothing here runs at game time.

The frozen law year is 2026. Season one plays the authored 2026 field below;
every later season is rebuilt from the finished domestic season, so this module
only describes what ships.

Field math (the whole point of the constants here):

- Libertadores = 47 clubs. F1 = 6 (one per BOL/ECU/PAR/PER/URU/VEN), F2 = 16
  (3 F1 winners + 13 entrants), F3 = 8 (the F2 winners), Group Stage = 32
  (28 direct + 4 F3 winners), R16 = 16.
- Sudamericana = 56 clubs. F1 = 32 (4 per non-BRA/ARG nation, intra-country
  pairs), Group Stage = 32 (16 F1 winners + 6 BRA + 6 ARG + 4 LIB F3 losers),
  KOPO = 16 (8 SUD group runners-up v 8 LIB group third-place clubs), R16 = 16.
- Recopa = 2 (previous Libertadores champion v previous Sudamericana champion).

Association slots are fixed at 2026: BRA 7 LIB + 6 SUD, ARG 6 LIB + 6 SUD, and
the other eight nations 4 LIB + 4 SUD each. A title holder from an association
grants one extra Libertadores group-stage berth without taking a domestic place.
"""

## Every association that enters CONMEBOL, with the plain name the seed stores.
## Brazil, Argentina, Colombia, Uruguay, Ecuador and Chile ship real leagues
## (#2254); the other four ship authored stubs.
ASSOCIATIONS = {
    "BRA": "Brazil",
    "ARG": "Argentina",
    "BOL": "Bolivia",
    "CHI": "Chile",
    "COL": "Colombia",
    "ECU": "Ecuador",
    "PAR": "Paraguay",
    "PER": "Peru",
    "URU": "Uruguay",
    "VEN": "Venezuela",
}

## The associations with no playable league: their entrants are authored stubs.
STUB_ASSOCIATIONS = ("BOL", "PAR", "PER", "VEN")

## Base places per association: (Libertadores, Sudamericana). Fixed at 2026.
ACCESS = {
    "BRA": (7, 6),
    "ARG": (6, 6),
    "BOL": (4, 4),
    "CHI": (4, 4),
    "COL": (4, 4),
    "ECU": (4, 4),
    "PAR": (4, 4),
    "PER": (4, 4),
    "URU": (4, 4),
    "VEN": (4, 4),
}

## Domestic league a CONMEBOL association enters from, where one is seeded.
ASSOCIATION_LEAGUE = {"BRA": "BSA", "ARG": "APD", "COL": "CPA", "URU": "URU1",
                      "ECU": "ECU1", "CHI": "CHI1"}

## The three competitions. `rounds` is the path in order; `drops` names where a
## round's losers go. `group_stage` is the 8×4 double round-robin that follows
## qualifying. A round id is unique per competition and doubles as the
## `competition_member` role a club enters in.
COMPETITIONS = {
    "LIB": {
        "id": "LIB", "name": "Copa Libertadores",
        "short_name": "LIBERTADORES", "country": "South America",
        "kind": "continental", "confederation": "CONMEBOL",
        "rules": {
            "bench": {"named": 12, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "confederation": "CONMEBOL",
            "group_stage": {"clubs": 32, "groups": 8, "size": 4, "pots": 4,
                            "matches": 6},
            "season_start": "2026-02-03", "season_end": "2026-11-28",
            "rounds": [
                {"id": "F1", "name": "First qualifying stage", "date": "2026-02-03",
                 "legs": 2, "second_leg": "2026-02-10"},
                {"id": "F2", "name": "Second qualifying stage", "date": "2026-02-17",
                 "legs": 2, "second_leg": "2026-02-24", "feeds": ["F1"]},
                {"id": "F3", "name": "Third qualifying stage", "date": "2026-03-03",
                 "legs": 2, "second_leg": "2026-03-10", "feeds": ["F2"]},
                {"id": "GS", "name": "Group stage", "date": "2026-04-07",
                 "legs": 0, "feeds": ["F3"]},
                {"id": "R16", "name": "Round of 16", "date": "2026-08-11",
                 "legs": 2, "second_leg": "2026-08-18"},
                {"id": "QF", "name": "Quarter-finals", "date": "2026-09-15",
                 "legs": 2, "second_leg": "2026-09-22"},
                {"id": "SF", "name": "Semi-finals", "date": "2026-10-20",
                 "legs": 2, "second_leg": "2026-10-27"},
                {"id": "F", "name": "Final", "date": "2026-11-28", "legs": 1},
            ],
            "drops": {
                "F3": [{"to": "SUD", "round": "GS", "count": 4}],
                "GS": [{"to": "SUD", "round": "KOPO", "count": 8}],
            },
        },
    },
    "SUD": {
        "id": "SUD", "name": "Copa Sudamericana",
        "short_name": "SUDAMERICANA", "country": "South America",
        "kind": "continental", "confederation": "CONMEBOL",
        "rules": {
            "bench": {"named": 12, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "confederation": "CONMEBOL",
            "group_stage": {"clubs": 32, "groups": 8, "size": 4, "pots": 4,
                            "matches": 6},
            "season_start": "2026-03-03", "season_end": "2026-11-21",
            "rounds": [
                {"id": "F1", "name": "First stage", "date": "2026-03-03", "legs": 1},
                {"id": "GS", "name": "Group stage", "date": "2026-04-07",
                 "legs": 0, "feeds": ["F1"]},
                {"id": "KOPO", "name": "Knockout play-offs", "date": "2026-07-14",
                 "legs": 2, "second_leg": "2026-07-21"},
                {"id": "R16", "name": "Round of 16", "date": "2026-08-11",
                 "legs": 2, "second_leg": "2026-08-18"},
                {"id": "QF", "name": "Quarter-finals", "date": "2026-09-15",
                 "legs": 2, "second_leg": "2026-09-22"},
                {"id": "SF", "name": "Semi-finals", "date": "2026-10-20",
                 "legs": 2, "second_leg": "2026-10-27"},
                {"id": "F", "name": "Final", "date": "2026-11-21", "legs": 1},
            ],
            "drops": {},
        },
    },
    "REC": {
        "id": "REC", "name": "Recopa Sudamericana",
        "short_name": "RECOPA", "country": "South America",
        "kind": "continental", "confederation": "CONMEBOL",
        "rules": {
            "bench": {"named": 12, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "confederation": "CONMEBOL",
            "season_start": "2026-02-18", "season_end": "2026-02-25",
            "rounds": [
                {"id": "F", "name": "Final", "date": "2026-02-18",
                 "second_leg": "2026-02-25", "legs": 2},
            ],
            "drops": {},
        },
    },
}

## The competition above each one: a losing club drops into this one.
TIER = {"LIB": "", "SUD": "LIB", "REC": ""}

## The four South American domestic cups and supercups. Same round vocabulary as
## `cup_seed_data`: id, name, date, [second_leg], ties, legs, extra_time, host,
## [venue], regional. R1-R2 of the Copa do Brasil are single leg; R3 to the final
## are two legs; every tie goes straight to penalties with no extra time.
## Copa Argentina is six single-leg neutral-venue rounds, also straight to kicks.
CUPS = {
    "CDB": {
        "id": "CDB", "name": "Copa do Brasil", "short_name": "COPA DO BRASIL",
        "country": "Brazil", "prefix": "CDB-", "kind": "cup",
        "rules": {
            "bench": {"named": 9, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "season_start": "2026-02-18", "season_end": "2026-11-25",
            "entrants": {"R1": 80, "R3": 12},
            "rounds": [
                {"id": "R1", "name": "First round", "date": "2026-02-18", "ties": 40, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "R2", "name": "Second round", "date": "2026-03-11", "ties": 20, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "R3", "name": "Third round", "date": "2026-04-22", "second_leg": "2026-04-29", "ties": 16, "legs": 2, "extra_time": False, "host": "draw", "regional": False},
                {"id": "R16", "name": "Round of 16", "date": "2026-05-13", "second_leg": "2026-05-20", "ties": 8, "legs": 2, "extra_time": False, "host": "draw", "regional": False},
                {"id": "QF", "name": "Quarter-finals", "date": "2026-08-05", "second_leg": "2026-08-12", "ties": 4, "legs": 2, "extra_time": False, "host": "draw", "regional": False},
                {"id": "SF", "name": "Semi-finals", "date": "2026-09-16", "second_leg": "2026-09-23", "ties": 2, "legs": 2, "extra_time": False, "host": "draw", "regional": False},
                {"id": "F", "name": "Final", "date": "2026-11-25", "second_leg": "2026-11-25", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Maracanã", "regional": False},
            ],
            "europe": {"competition": "LIB", "round": "GS"},
        },
    },
    "SCB": {
        "id": "SCB", "name": "Supercopa Rei", "short_name": "SUPERCOPA REI",
        "country": "Brazil", "prefix": "SCB-", "kind": "supercup",
        "rules": {
            "bench": {"named": 9, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "season_start": "2026-02-01", "season_end": "2026-02-01",
            "entrants": {"F": 2},
            "rounds": [
                {"id": "F", "name": "Final", "date": "2026-02-01", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estádio Nacional de Brasília", "regional": False},
            ],
            "europe": {"competition": "", "round": ""},
        },
    },
    "CAR": {
        "id": "CAR", "name": "Copa Argentina", "short_name": "COPA ARGENTINA",
        "country": "Argentina", "prefix": "CAR-", "kind": "cup",
        "rules": {
            "bench": {"named": 9, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "season_start": "2026-01-21", "season_end": "2026-11-04",
            "entrants": {"R1": 64},
            "rounds": [
                {"id": "R1", "name": "First round", "date": "2026-01-21", "ties": 32, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Único de La Plata", "regional": False},
                {"id": "R2", "name": "Second round", "date": "2026-03-18", "ties": 16, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Malvinas Argentinas", "regional": False},
                {"id": "R16", "name": "Round of 16", "date": "2026-05-06", "ties": 8, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Mario Alberto Kempes", "regional": False},
                {"id": "QF", "name": "Quarter-finals", "date": "2026-07-15", "ties": 4, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Malvinas Argentinas", "regional": False},
                {"id": "SF", "name": "Semi-finals", "date": "2026-09-09", "ties": 2, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Único de La Plata", "regional": False},
                {"id": "F", "name": "Final", "date": "2026-11-04", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Mario Alberto Kempes", "regional": False},
            ],
            "europe": {"competition": "LIB", "round": "GS"},
        },
    },
    "SCA": {
        "id": "SCA", "name": "Supercopa Argentina", "short_name": "SUPERCOPA ARGENTINA",
        "country": "Argentina", "prefix": "SCA-", "kind": "supercup",
        "rules": {
            "bench": {"named": 9, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "season_start": "2026-01-25", "season_end": "2026-01-25",
            "entrants": {"F": 2},
            "rounds": [
                {"id": "F", "name": "Final", "date": "2026-01-25", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Malvinas Argentinas", "regional": False},
            ],
            "europe": {"competition": "", "round": ""},
        },
    },
    ## Copa Colombia (#2254): 36 clubs. The bottom eight Primera B clubs play a
    ## single-leg preliminary round; its four winners join the other 28 league
    ## clubs in a two-leg round of 32. Two-leg ties to the semi-finals, a
    ## single-leg final, straight to penalties throughout.
    "CCO": {
        "id": "CCO", "name": "Copa Colombia", "short_name": "COPA COLOMBIA",
        "country": "Colombia", "prefix": "CCO-", "kind": "cup",
        "rules": {
            "bench": {"named": 9, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "season_start": "2026-02-25", "season_end": "2026-11-04",
            "entrants": {"R1": 8, "R2": 28},
            "rounds": [
                {"id": "R1", "name": "First round", "date": "2026-02-25", "ties": 4, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "R2", "name": "Round of 32", "date": "2026-03-18", "second_leg": "2026-04-15", "ties": 16, "legs": 2, "extra_time": False, "host": "draw", "regional": False},
                {"id": "R16", "name": "Round of 16", "date": "2026-05-06", "second_leg": "2026-05-20", "ties": 8, "legs": 2, "extra_time": False, "host": "draw", "regional": False},
                {"id": "QF", "name": "Quarter-finals", "date": "2026-08-12", "second_leg": "2026-08-26", "ties": 4, "legs": 2, "extra_time": False, "host": "draw", "regional": False},
                {"id": "SF", "name": "Semi-finals", "date": "2026-09-16", "second_leg": "2026-09-30", "ties": 2, "legs": 2, "extra_time": False, "host": "draw", "regional": False},
                {"id": "F", "name": "Final", "date": "2026-11-04", "ties": 1, "legs": 1, "extra_time": False, "host": "draw", "regional": False},
            ],
            "europe": {"competition": "LIB", "round": "GS"},
        },
    },
    ## Copa AUF Uruguay (#2254): 32 clubs in round one -- 16 Primera, 14
    ## Segunda and two interior (OFI) amateur clubs. Single-leg ties hosted by
    ## the lower-tier club, a neutral final at the Centenario, straight to
    ## penalties.
    "CAU": {
        "id": "CAU", "name": "Copa AUF Uruguay", "short_name": "COPA AUF URUGUAY",
        "country": "Uruguay", "prefix": "CAU-", "kind": "cup",
        "rules": {
            "bench": {"named": 9, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "season_start": "2026-04-08", "season_end": "2026-11-11",
            "entrants": {"R1": 32},
            "rounds": [
                {"id": "R1", "name": "First round", "date": "2026-04-08", "ties": 16, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "R16", "name": "Round of 16", "date": "2026-05-13", "ties": 8, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "QF", "name": "Quarter-finals", "date": "2026-08-19", "ties": 4, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "SF", "name": "Semi-finals", "date": "2026-09-23", "ties": 2, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Centenario", "regional": False},
                {"id": "F", "name": "Final", "date": "2026-11-11", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Centenario", "regional": False},
            ],
            "europe": {"competition": "LIB", "round": "GS"},
        },
    },
    ## Copa Ecuador (#2254): 32 clubs in round one -- 16 Serie A, 10 Serie B and
    ## six Segunda Categoría clubs. Single-leg ties hosted by the lower-tier
    ## club, a neutral final, straight to penalties.
    "CEC": {
        "id": "CEC", "name": "Copa Ecuador", "short_name": "COPA ECUADOR",
        "country": "Ecuador", "prefix": "CEC-", "kind": "cup",
        "rules": {
            "bench": {"named": 9, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "season_start": "2026-04-22", "season_end": "2026-11-18",
            "entrants": {"R1": 32},
            "rounds": [
                {"id": "R1", "name": "First round", "date": "2026-04-22", "ties": 16, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "R16", "name": "Round of 16", "date": "2026-07-22", "ties": 8, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "QF", "name": "Quarter-finals", "date": "2026-08-26", "ties": 4, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "SF", "name": "Semi-finals", "date": "2026-09-30", "ties": 2, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "F", "name": "Final", "date": "2026-11-18", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Olímpico Atahualpa", "regional": False},
            ],
            "europe": {"competition": "LIB", "round": "GS"},
        },
    },
    ## Copa Chile (#2254): 32 clubs in round one -- 16 Primera División and 16
    ## Primera B. Single-leg ties hosted by the lower-tier club, a neutral final
    ## at the Estadio Nacional, straight to penalties.
    "CCH": {
        "id": "CCH", "name": "Copa Chile", "short_name": "COPA CHILE",
        "country": "Chile", "prefix": "CCH-", "kind": "cup",
        "rules": {
            "bench": {"named": 9, "changes": 5, "stoppages": 3,
                      "et_extra_sub": True, "et_extra_opportunity": True},
            "season_start": "2026-03-11", "season_end": "2026-11-25",
            "entrants": {"R1": 32},
            "rounds": [
                {"id": "R1", "name": "First round", "date": "2026-03-11", "ties": 16, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "R16", "name": "Round of 16", "date": "2026-05-27", "ties": 8, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "QF", "name": "Quarter-finals", "date": "2026-08-05", "ties": 4, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "SF", "name": "Semi-finals", "date": "2026-09-09", "ties": 2, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
                {"id": "F", "name": "Final", "date": "2026-11-25", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Nacional", "regional": False},
            ],
            "europe": {"competition": "LIB", "round": "GS"},
        },
    },
}

## The frozen 2026 Libertadores field, by association and entry round.
## `F1` is one club per qualifying nation; `F2` and `GS` name the entrants by
## association. Counts must equal the field math in the module docstring.
LIB_ENTRANTS = {
    "F1": [("BOL", 1), ("ECU", 1), ("PAR", 1), ("PER", 1), ("URU", 1), ("VEN", 1)],
    "F2": [("BRA", 2), ("ARG", 1), ("CHI", 2), ("COL", 2),
           ("BOL", 1), ("ECU", 1), ("PAR", 1), ("PER", 1), ("URU", 1), ("VEN", 1)],
    "GS": [("BRA", 5), ("ARG", 5),
           ("BOL", 2), ("CHI", 2), ("COL", 2), ("ECU", 2),
           ("PAR", 2), ("PER", 2), ("URU", 2), ("VEN", 2)],
}

## The frozen 2026 Sudamericana field. `F1` is four per non-BRA/ARG nation,
## `GS` is six BRA + six ARG; the LIB drops fill the rest at runtime.
SUD_ENTRANTS = {
    "F1": [("BOL", 4), ("CHI", 4), ("COL", 4), ("ECU", 4),
           ("PAR", 4), ("PER", 4), ("URU", 4), ("VEN", 4)],
    "GS": [("BRA", 6), ("ARG", 6)],
}

## The frozen 2026 Recopa pair, by association and domestic role. Season one
## names them explicitly; later seasons read the finished champions.
REC_PRIORS = ("BRA", "ARG")

## Frozen 2026 CONMEBOL club ranking. The number is a seeding score, high first;
## the seed stores it so pots and qualifying seeding are deterministic and never
## recomputed from a live table. Order is the published 2026 band: the Brazilian
## and Argentine giants, then the Chilean, Colombian, Ecuadorian and Uruguayan
## contenders, then the rest. A club not listed here sorts last by id.
CLUB_RANKING = {
    "BRA": ["Flamengo", "Palmeiras", "Botafogo", "Fluminense", "São Paulo",
            "Internacional", "Grêmio", "Corinthians", "Cruzeiro", "Atlético-MG",
            "Bahia", "Vasco da Gama", "Santos", "Athletico Paranaense",
            "Red Bull Bragantino", "Coritiba", "Vitória", "Mirassol"],
    "ARG": ["River Plate", "Boca Juniors", "Racing Club", "Estudiantes de La Plata",
            "Vélez Sarsfield", "Independiente", "Talleres (Córdoba)", "San Lorenzo",
            "Rosario Central", "Newell's Old Boys", "Lanús", "Huracán",
            "Argentinos Juniors", "Belgrano (Córdoba)", "Gimnasia La Plata",
            "Defensa y Justicia", "Banfield", "Tigre"],
    "CHI": ["Colo-Colo", "Universidad Católica", "Universidad de Chile", "Palestino",
            "Cobresal", "Huachipato", "Ñublense", "Audax Italiano", "Everton de Viña"],
    "COL": ["Atlético Nacional", "Millonarios", "Junior", "Deportivo Cali",
            "América de Cali", "Independiente Medellín", "Santa Fe", "Once Caldas",
            "Deportivo Pereira"],
    "ECU": ["Independiente del Valle", "LDU Quito", "Barcelona SC", "Emelec",
            "Universidad Católica del Ecuador", "Aucas", "Orense", "Delfín",
            "Macará"],
    "PAR": ["Olimpia", "Cerro Porteño", "Libertad", "Guaraní",
            "Nacional Asunción", "Sportivo Luqueño", "Tacuary", "General Caballero",
            "Sportivo Ameliano"],
    "PER": ["Universitario", "Alianza Lima", "Sporting Cristal", "Melgar",
            "Cienciano", "Cusco FC", "Sport Boys", "UTC Cajamarca", "Alianza Atlético"],
    "URU": ["Peñarol", "Nacional", "Defensor Sporting", "Danubio",
            "Liverpool Montevideo", "Montevideo City Torque", "Boston River",
            "Cerro Largo", "Racing Montevideo"],
    "BOL": ["Bolívar", "The Strongest", "Always Ready", "Blooming",
            "Universitario de Vinto", "Nacional Potosí", "Guabirá", "Oriente Petrolero",
            "Real Santa Cruz"],
    "VEN": ["Deportivo Táchira", "Caracas", "Metropolitanos", "Academia Puerto Cabello",
            "Deportivo La Guaira", "Estudiantes de Mérida", "Portuguesa", "Hermanos Colmenárez",
            "Universidad Central"],
}

## The 36 authored stubs: nine per stub association — four Libertadores,
## four Sudamericana and one title-holder reserve. Each is (name, abbr, city,
## band, slot) where `slot` is LIB, SUD or RES. The band is a playable rating.
## The names come from CLUB_RANKING's four stub nations so the reserved pool
## reads as that country's real contenders; the reserve is the ninth-ranked club.
STUB_SLOTS = ("LIB", "LIB", "LIB", "LIB", "SUD", "SUD", "SUD", "SUD", "RES")

## Synthetic squad name pools for a stub, by association.
STUB_NAMES = {
    "first": ["A.", "B.", "C.", "D.", "E.", "F.", "G.", "H.", "J.", "L.",
              "M.", "N.", "P.", "R.", "S.", "T."],
    "last": [
        "Silva", "Santos", "Souza", "Oliveira", "Pereira", "Lima", "Costa",
        "Ferreira", "Almeida", "Rodríguez", "González", "Martínez", "López",
        "García", "Fernández", "Romero", "Sosa", "Torres", "Ramírez", "Flores",
        "Vargas", "Rojas", "Mendoza", "Castro", "Ortiz", "Núñez", "Cabrera",
        "Reyes", "Medina", "Herrera", "Aguirre", "Vega", "Campos", "Ríos",
    ],
}

## The Copa do Brasil's 52 lower-tier clubs (Série C/D and state entrants),
## distinct from the 40 league clubs. (name, abbr, city, band).
BRA_CUP_STUBS = [
    ("ABC", "ABC", "Natal", 57), ("Amazonas", "AMA", "Manaus", 56),
    ("América-RN", "AMR", "Natal", 55), ("Anápolis", "ANA", "Anápolis", 55),
    ("Aparecidense", "APA", "Aparecida de Goiânia", 54),
    ("Athletic-MG", "AMG2", "São João del-Rei", 56),
    ("Atlético de Alagoinhas", "AAL", "Alagoinhas", 53),
    ("Botafogo-PB", "BPB", "João Pessoa", 56),
    ("Brasil de Pelotas", "BPE", "Pelotas", 54),
    ("Brusque", "BRU", "Brusque", 57), ("Caxias", "CAX", "Caxias do Sul", 56),
    ("Confiança", "CON", "Aracaju", 55), ("CSA", "CSA", "Maceió", 58),
    ("Ferroviária", "FER", "Araraquara", 57), ("Figueirense", "FIG", "Florianópolis", 58),
    ("Floresta", "FLO", "Fortaleza", 54), ("Guarani", "GUA", "Campinas", 58),
    ("Inter de Limeira", "ILM", "Limeira", 53), ("Itabaiana", "ITA", "Itabaiana", 53),
    ("Jacuipense", "JAC", "Riachão do Jacuípe", 52), ("Joinville", "JOI", "Joinville", 53),
    ("Juazeirense", "JUA", "Juazeiro", 53), ("Manaus", "MAN", "Manaus", 54),
    ("Maringá", "MAR", "Maringá", 55), ("Moto Club", "MOT", "São Luís", 52),
    ("Paysandu", "PAY", "Belém", 59), ("Pouso Alegre", "POA", "Pouso Alegre", 52),
    ("Retrô", "RET", "Camaragibe", 54), ("Rio Branco-ES", "RBE", "Vitória", 51),
    ("Sampaio Corrêa", "SAM", "São Luís", 58), ("Santa Cruz", "STC", "Recife", 59),
    ("São José-RS", "SJO", "Porto Alegre", 53), ("Sergipe", "SER", "Aracaju", 52),
    ("Tombense", "TOM", "Tombos", 56), ("Treze", "TRE", "Campina Grande", 53),
    ("Tuna Luso", "TUN", "Belém", 51), ("Vitória-ES", "VES", "Vitória", 52),
    ("Volta Redonda", "VOL", "Volta Redonda", 55), ("Ypiranga", "YPI", "Erechim", 56),
    ("Altos", "ALT", "Altos", 52), ("Apucarana", "APU", "Apucarana", 51),
    ("Bahia de Feira", "BDF", "Feira de Santana", 52),
    ("Caldense", "CAL", "Poços de Caldas", 51), ("Cianorte", "CIA", "Cianorte", 52),
    ("Fast Clube", "FAS", "Manaus", 50), ("Hercílio Luz", "HER", "Tubarão", 51),
    ("Ipatinga", "IPA", "Ipatinga", 52), ("Marcílio Dias", "MDI", "Itajaí", 52),
    ("Novo Hamburgo", "NHA", "Novo Hamburgo", 53), ("Paraná", "PAR", "Curitiba", 57),
    ("Portuguesa-SP", "POR2", "São Paulo", 55), ("Santo André", "STA", "Santo André", 54),
]

## The Copa Argentina's 19 lower-tier clubs (Primera B / Federal A), distinct
## from the 66 league clubs. (name, abbr, city, band).
ARG_CUP_STUBS = [
    ("Arsenal de Sarandí", "ARS", "Sarandí", 58),
    ("Brown de Adrogué", "BRO", "Adrogué", 55),
    ("Defensores Unidos", "DUN", "Zárate", 53),
    ("Deportivo Español", "DES", "Buenos Aires", 53),
    ("Deportivo Merlo", "DME", "Merlo", 52),
    ("Estudiantes de Caseros", "ECA", "Caseros", 54),
    ("Flandria", "FLA", "Jáuregui", 52),
    ("Guillermo Brown", "GBR", "Puerto Madryn", 55),
    ("Olimpo", "OLI", "Bahía Blanca", 56),
    ("San Martín de Burzaco", "SMB", "Burzaco", 52),
    ("Villa Dálmine", "VDA", "Campana", 53),
    ("Alvarado", "ALV", "Mar del Plata", 55),
    ("Argentino de Quilmes", "AQM", "Quilmes", 52),
    ("Comunicaciones", "COM", "Buenos Aires", 53),
    ("Deportivo Armenio", "DAR", "Ingeniero Maschwitz", 52),
    ("Excursionistas", "EXC", "Buenos Aires", 51),
    ("Fénix", "FEN", "Pilar", 51),
    ("Ituzaingó", "ITU", "Ituzaingó", 51),
    ("Villa San Carlos", "VSC", "Berisso", 52),
]


def stubs() -> list[tuple[str, str, str, int, str, str]]:
    """The 36 authored stubs: (name, abbr, city, band, iso, slot).

    A stub nation's nine ranked clubs are partitioned by the same allocation
    the entrant list uses: the first four are its Libertadores clubs, the next
    four its Sudamericana clubs, and the ninth is its title-holder reserve.
    """
    out: list[tuple[str, str, str, int, str, str]] = []
    bands = {"BOL": 62, "PAR": 63, "PER": 62, "VEN": 60}
    for iso in STUB_ASSOCIATIONS:
        names = CLUB_RANKING[iso]
        city = ASSOCIATIONS[iso]
        for i, slot in enumerate(STUB_SLOTS):
            name = names[i]
            abbr = _abbr(name)
            out.append((name, abbr, city, bands[iso], iso, slot))
    return out


def _abbr(name: str) -> str:
    import unicodedata

    ascii_name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode("ascii")
    parts = [p for p in ascii_name.replace("-", " ").replace("(", " ").replace(")", " ").split()
             if p]
    letters = "".join(p[0] for p in parts[:4]).upper()
    letters = "".join(c for c in letters if c.isalnum())
    return letters if len(letters) >= 2 else ascii_name[:3].upper()


def entrants() -> dict[str, dict[str, list[tuple[str, str]]]]:
    """Season one's frozen field by competition, round and association.

    Each association's ranked pool is consumed in prestige order: the
    Libertadores field takes the strongest clubs, the Sudamericana field the
    next, so no club holds two live entries. Every association reads
    `CLUB_RANKING`; the seed resolves the names of the six playable nations to
    seeded clubs and the other four to stubs.

    LIB order is GS, F2, F1 (strongest first); SUD order is GS, F1.
    """
    lib_pools = {iso: list(CLUB_RANKING[iso]) for iso in CLUB_RANKING}
    sud_pools = {iso: [] for iso in CLUB_RANKING}
    for iso in CLUB_RANKING:
        lib_total = sum(_per_association(LIB_ENTRANTS, iso))
        lib_pools[iso] = lib_pools[iso][:lib_total]
        rest = CLUB_RANKING[iso][lib_total:]
        sud_total = sum(_per_association(SUD_ENTRANTS, iso))
        sud_pools[iso] = rest[:sud_total]

    field: dict[str, dict[str, list[tuple[str, str]]]] = {"LIB": {}, "SUD": {}, "REC": {}}
    cursor = {iso: 0 for iso in CLUB_RANKING}
    for round_id in ("GS", "F2", "F1"):
        rows = LIB_ENTRANTS.get(round_id, [])
        pool: list[tuple[str, str]] = []
        for iso, count in rows:
            for _ in range(count):
                pool.append((iso, lib_pools[iso][cursor[iso]]))
                cursor[iso] += 1
        field["LIB"][round_id] = pool

    cursor = {iso: 0 for iso in CLUB_RANKING}
    for round_id in ("GS", "F1"):
        rows = SUD_ENTRANTS.get(round_id, [])
        pool = []
        for iso, count in rows:
            for _ in range(count):
                pool.append((iso, sud_pools[iso][cursor[iso]]))
                cursor[iso] += 1
        field["SUD"][round_id] = pool
    return field


def _per_association(rounds: dict[str, list[tuple[str, int]]], iso: str) -> list[int]:
    return [count for rows in rounds.values() for entrant_iso, count in rows
            if entrant_iso == iso]

