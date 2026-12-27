"""Cup competitions, entry stubs and frozen priors for the shipped seed.

The cup catalogue is data, not code: each entry names its rounds, the round a
club enters, the tie rules that round plays under and the European slot its
winner fills. The stub lists are the clubs outside the shipped tiers that the
cup entry pools need, drawn from the 2025-26 Primera Federacion and Segunda
Federacion (Spain), the 2026-27 DFB-Pokal participants outside the Bundesliga
pair (Germany) and the National League North and South (England). A stub is an
identity and a rating band only: the seed mints a synthetic squad, never a
licensed one.

`tools/seed/pl_snapshot.py` imports this module; nothing here runs at game time.
"""

## Round shape: id, name, date, ties, legs, extra time, host, venue, regional.
## `host` is `lower` (the lower-tier club hosts), `draw` (the first club drawn
## hosts) or `neutral` (played at the named `venue` with no home advantage).
## `entrants` counts the clubs that enter that round (not the round's field).
## Extra time only where the real competition plays it: the Carabao rounds 1-4
## and both one-match supercups go straight to penalties.

## Hosting follows the real draws: the FA Cup's first five proper rounds keep
## the club drawn first at home whatever the tiers, the quarter-final draws the
## same way, and only the semis and final go neutral. The other cups keep their
## own lower-tier hosting until their own law says otherwise.
FA_CUP = {
    "id": "FAC", "name": "FA Cup", "short_name": "FA CUP", "country": "England",
    "prefix": "FAC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-11-07", "season_end": "2027-05-22",
        "entrants": {"R1": 80, "R3": 44},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-11-07", "ties": 40, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "R2", "name": "Second round", "date": "2026-12-05", "ties": 20, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "R3", "name": "Third round", "date": "2027-01-09", "ties": 32, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "R4", "name": "Fourth round", "date": "2027-02-13", "ties": 16, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "R5", "name": "Fifth round", "date": "2027-03-06", "ties": 8, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-04-03", "ties": 4, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-24", "ties": 2, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Wembley Stadium", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-22", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Wembley Stadium", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "LP"},
    },
}

CARABAO_CUP = {
    "id": "EFLC", "name": "Carabao Cup", "short_name": "CARABAO CUP", "country": "England",
    "prefix": "EFLC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-07-27", "season_end": "2027-03-21",
        "entrants": {"PR": 4, "R1": 68, "R2": 11, "R3": 9},
        "rounds": [
            {"id": "PR", "name": "Preliminary round", "date": "2026-07-27", "ties": 2, "legs": 1, "extra_time": False, "host": "draw", "regional": True},
            {"id": "R1", "name": "First round", "date": "2026-08-03", "ties": 35, "legs": 1, "extra_time": False, "host": "lower", "regional": True},
            {"id": "R2", "name": "Second round", "date": "2026-08-24", "ties": 23, "legs": 1, "extra_time": False, "host": "lower", "regional": True},
            {"id": "R3", "name": "Third round", "date": "2026-09-07", "ties": 16, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
            {"id": "R4", "name": "Fourth round", "date": "2026-10-26", "ties": 8, "legs": 1, "extra_time": False, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2026-12-14", "ties": 4, "legs": 1, "extra_time": False, "host": "draw", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-01-11", "second_leg": "2027-02-01", "legs": 2, "extra_time": True, "host": "draw", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-03-21", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Wembley Stadium", "regional": False},
        ],
        "europe": {"competition": "UECL", "round": "PO"},
    },
}

COMMUNITY_SHIELD = {
    "id": "CS", "name": "Community Shield", "short_name": "COMMUNITY SHIELD", "country": "England",
    "prefix": "CS-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": False},
        "season_start": "2026-08-16", "season_end": "2026-08-16",
        "entrants": {"F": 2},
        "rounds": [{"id": "F", "name": "Final", "date": "2026-08-16", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Wembley Stadium", "regional": False}],
        "europe": {},
    },
}

COPA_DEL_REY = {
    "id": "CDR", "name": "Copa del Rey", "short_name": "COPA DEL REY", "country": "Spain",
    "prefix": "CDR-", "kind": "cup",
    "rules": {
        "bench": {"named": 12, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-09-26", "season_end": "2027-04-24",
        "entrants": {"PR": 20, "R1": 102, "R32": 4},
        "rounds": [
            {"id": "PR", "name": "Preliminary round", "date": "2026-09-26", "second_leg": "2026-10-03", "ties": 10, "legs": 2, "extra_time": True, "host": "draw", "regional": False},
            {"id": "R1", "name": "First round", "date": "2026-10-27", "ties": 56, "legs": 1, "extra_time": True, "host": "lower", "regional": True},
            {"id": "R2", "name": "Second round", "date": "2026-12-02", "ties": 28, "legs": 1, "extra_time": True, "host": "lower", "regional": True},
            {"id": "R32", "name": "Round of 32", "date": "2026-12-16", "ties": 16, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2027-01-06", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-01-13", "ties": 4, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-02-10", "second_leg": "2027-03-03", "ties": 2, "legs": 2, "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-04-24", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Estadio de La Cartuja", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "LP"},
    },
}

SUPERCOPA = {
    "id": "SCE", "name": "Supercopa de España", "short_name": "SUPERCOPA", "country": "Spain",
    "prefix": "SCE-", "kind": "supercup",
    "rules": {
        "bench": {"named": 12, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2027-02-02", "season_end": "2027-02-06",
        "entrants": {"SF": 4},
        "rounds": [
            {"id": "SF", "name": "Semi-finals", "date": "2027-02-02", "ties": 2, "legs": 1, "extra_time": True, "host": "neutral", "venue": "King Abdullah Sports City", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-02-06", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "King Abdullah Sports City", "regional": False},
        ],
        "europe": {},
    },
}

DFB_POKAL = {
    "id": "DFBP", "name": "DFB-Pokal", "short_name": "DFB-POKAL", "country": "Germany",
    "prefix": "DFBP-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": True},
        "season_start": "2026-08-21", "season_end": "2027-05-29",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-08-21", "ties": 32, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "Second round", "date": "2026-10-27", "ties": 16, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-12-01", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-02", "ties": 4, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-20", "ties": 2, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-29", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Olympiastadion Berlin", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "LP"},
    },
}

DFL_SUPERCUP = {
    "id": "DFLS", "name": "DFL-Supercup", "short_name": "DFL-SUPERCUP", "country": "Germany",
    "prefix": "DFLS-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": False},
        "season_start": "2026-08-22", "season_end": "2026-08-22",
        "entrants": {"F": 2},
        "rounds": [{"id": "F", "name": "Final", "date": "2026-08-22", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Signal Iduna Park", "regional": False}],
        "europe": {},
    },
}

## The 44-club Coppa Italia of the real 2026/27 calendar: a preliminary round of
## eight (four Serie B, four Serie C), a round of 32, a round of 16 joined by the
## eight seeded Serie A clubs (the 2025/26 holders and the league's ranked 2-8),
## then quarter-finals, two-leg semi-finals and a final in its own weekend slot.
## The single-leg rounds play extra time and penalties; the lower-division club
## hosts until the semis hand the first leg to the club drawn first.
COPPA_ITALIA = {
    "id": "CI", "name": "Coppa Italia", "short_name": "COPPA ITALIA", "country": "Italy",
    "prefix": "CI-", "kind": "cup",
    "rules": {
        "bench": {"named": 12, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-08", "season_end": "2027-05-15",
        "entrants": {"PR": 8, "R1": 28, "R16": 8},
        "rounds": [
            {"id": "PR", "name": "Preliminary round", "date": "2026-08-08", "ties": 4, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R1", "name": "First round", "date": "2026-08-14", "ties": 16, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "Second round", "date": "2026-09-01", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-12-02", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-03", "ties": 4, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-03-02", "second_leg": "2027-04-20", "ties": 2, "legs": 2, "extra_time": True, "host": "draw", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-15", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Stadio Olimpico", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "LP"},
    },
}

## The Supercoppa reverted to the two-team match from 2026/27: the Serie A
## champion against the Coppa winner, in January, extra time then penalties.
SUPERCOPPA_ITALIANA = {
    "id": "SCI", "name": "Supercoppa Italiana", "short_name": "SUPERCOPPA", "country": "Italy",
    "prefix": "SCI-", "kind": "supercup",
    "rules": {
        "bench": {"named": 12, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2027-01-06", "season_end": "2027-01-06",
        "entrants": {"F": 2},
        "rounds": [{"id": "F", "name": "Final", "date": "2027-01-06", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Stadio Diego Armando Maradona", "regional": False}],
        "europe": {},
    },
}

## The KNVB Beker of the real 2026/27 calendar, cut to the seed: the Eredivisie
## and Eerste Divisie (38 clubs) plus amateur stubs fill a single-leg knockout.
## The lower-division club hosts until the final, which is neutral, and every
## round plays extra time and penalties. The winner takes the UEL league-phase
## place the Dutch access list hands its cup.
KNVB_BEKER = {
    "id": "KNVB", "name": "KNVB Beker", "short_name": "KNVB BEKER", "country": "Netherlands",
    "prefix": "KNVB-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-09-22", "season_end": "2027-04-25",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-09-22", "ties": 32, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "Second round", "date": "2026-11-03", "ties": 16, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-12-15", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-02", "ties": 4, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-03-02", "ties": 2, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-04-25", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "De Kuip", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "LP"},
    },
}

## The Johan Cruijff Schaal: the Eredivisie champion against the KNVB Beker
## winner, at the champion's ground (a double sends the league runner-up). The
## seed freezes season one's pair; the rollover writes the venue from the host.
JOHAN_CRUIJFF_SCHAAL = {
    "id": "JCS", "name": "Johan Cruijff Schaal", "short_name": "JOHAN CRUIJFF SCHAAL",
    "country": "Netherlands",
    "prefix": "JCS-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": False},
        "season_start": "2026-08-02", "season_end": "2026-08-02",
        "entrants": {"F": 2},
        "rounds": [{"id": "F", "name": "Final", "date": "2026-08-02", "ties": 1, "legs": 1, "extra_time": False, "host": "draw", "regional": False}],
        "europe": {},
    },
}

## The Coupe de France of the real 2026/27 calendar, staggered by division: the
## Round 8 (late November) takes the 18 Ligue 2 clubs plus 74 lower-tier stubs
## (92 clubs, 46 ties) and the Round of 64 (late December) adds the 18 Ligue 1
## clubs to those 46 winners (64 clubs, 32 ties). Every tie up to the semi-finals
## goes straight to penalties when level at 90'; only the Final plays extra time.
## The first club drawn hosts unless the second drawn club is two divisions
## lower (`lower_two`), and the Final is neutral at the Stade de France. The
## winner takes the UEL league-phase place.
COUPE_DE_FRANCE = {
    "id": "CDF", "name": "Coupe de France", "short_name": "COUPE DE FRANCE",
    "country": "France", "prefix": "CDF-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-11-21", "season_end": "2027-05-15",
        "entrants": {"R8": 92, "R64": 18},
        "rounds": [
            {"id": "R8", "name": "Round 8", "date": "2026-11-21", "ties": 46, "legs": 1, "extra_time": False, "host": "lower_two", "regional": True},
            {"id": "R64", "name": "Round of 64", "date": "2026-12-19", "ties": 32, "legs": 1, "extra_time": False, "host": "lower_two", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2027-01-23", "ties": 16, "legs": 1, "extra_time": False, "host": "lower_two", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2027-02-06", "ties": 8, "legs": 1, "extra_time": False, "host": "lower_two", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-27", "ties": 4, "legs": 1, "extra_time": False, "host": "lower_two", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-17", "ties": 2, "legs": 1, "extra_time": False, "host": "lower_two", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-15", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Stade de France", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "LP"},
    },
}

## The Trophée des Champions: the Ligue 1 champion against the Coupe de France
## winner, a single mid-August match at the Stade de France, straight to
## penalties when level at 90'.
TROPHEE_DES_CHAMPIONS = {
    "id": "TDC", "name": "Trophée des Champions", "short_name": "TROPHEE DES CHAMPIONS",
    "country": "France", "prefix": "TDC-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": False},
        "season_start": "2026-08-16", "season_end": "2026-08-16",
        "entrants": {"F": 2},
        "rounds": [{"id": "F", "name": "Final", "date": "2026-08-16", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Stade de France", "regional": False}],
        "europe": {},
    },
}

## The Taca de Portugal: a 58-club staggered knockout. Round 1 takes the 24
## lower-tier stubs (12 ties); round 2 adds the 16 Liga Portugal 2 non-reserve
## clubs to those 12 winners (14 ties); round 3 adds the 18 Liga Portugal 1 clubs
## to the 14 winners (32 clubs, 16 ties); then the round of 16, quarter-finals,
## a two-legged semi-final and a single neutral Final at the Estadio Nacional.
## The lower-division club hosts a single leg (same division -> the first club
## drawn). No away goals, no region series. The winner enters the UEL league
## phase.
TACA_DE_PORTUGAL = {
    "id": "TDP", "name": "Taca de Portugal", "short_name": "TACA DE PORTUGAL",
    "country": "Portugal", "prefix": "TDP-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-10-17", "season_end": "2027-05-30",
        "entrants": {"R1": 24, "R2": 16, "R3": 18},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-10-17", "ties": 12, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "Second round", "date": "2026-11-21", "ties": 14, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R3", "name": "Third round", "date": "2026-12-19", "ties": 16, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2027-01-16", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-10", "ties": 4, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-14", "second_leg": "2027-04-28", "ties": 2, "legs": 2, "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-30", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Estadio Nacional", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "LP"},
    },
}

## The Taca da Liga: eight clubs from the prior season (Liga Portugal 1 1st-6th
## and Liga Portugal 2 1st-2nd; a reserve-side place passes down the eligible
## Liga Portugal 2 order, and an LP2-off save reads LP1 7th-8th). The
## quarter-finals are single legs seeded by prior-season place (1 v 8, 2 v 7,
## 3 v 6, 4 v 5) and hosted by the higher place; the semi-finals and final are
## single legs at the Estadio Municipal de Braga. Every tie goes straight to
## penalties when level. No European slot.
TACA_DA_LIGA = {
    "id": "TDL", "name": "Taca da Liga", "short_name": "TACA DA LIGA",
    "country": "Portugal", "prefix": "TDL-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": False},
        "season_start": "2026-09-23", "season_end": "2027-01-27",
        "entrants": {"QF": 8},
        "rounds": [
            {"id": "QF", "name": "Quarter-finals", "date": "2026-09-23", "ties": 4, "legs": 1, "extra_time": False, "host": "draw", "seeded": True, "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-01-20", "ties": 2, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Municipal de Braga", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-01-27", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Municipal de Braga", "regional": False},
        ],
        "europe": {},
    },
}

## The Supertaca Candido de Oliveira: the Liga Portugal 1 champion against the
## Taca de Portugal winner, a single neutral match at the Estadio Municipal de
## Aveiro. On a double the opponent is the Liga Portugal 1 runner-up (house rule,
## named on the FIELD line); the seed freezes season one's pair.
SUPERTACA = {
    "id": "SCO", "name": "Supertaca Candido de Oliveira", "short_name": "SUPERTACA",
    "country": "Portugal", "prefix": "SCO-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": False},
        "season_start": "2026-08-09", "season_end": "2026-08-09",
        "entrants": {"F": 2},
        "rounds": [{"id": "F", "name": "Final", "date": "2026-08-09", "ties": 1, "legs": 1, "extra_time": False, "host": "neutral", "venue": "Estadio Municipal de Aveiro", "regional": False}],
        "europe": {},
    },
}

## The Croky Cup of the 2026/27 house cut: the 18 lower-tier stubs, the 12
## non-reserve Challenger Pro League clubs and the two Pro League clubs the prior
## sends early enter the early professional round (32 clubs, 16 ties); the other
## 16 Pro League clubs join at the round of 32. The U23 sides do not enter (real
## 2026/27 law). The quarter-finals are single leg, the semi-finals two legs and
## the final is neutral at the Koning Boudewijnstadion. Every seeded round plays
## extra time then penalties; the winner takes the UEL play-off place.
CROKY_CUP = {
    "id": "CC", "name": "Croky Cup", "short_name": "CROKY CUP",
    "country": "Belgium", "prefix": "CC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-07-25", "season_end": "2027-05-16",
        "entrants": {"R1": 32, "R2": 16},
        "rounds": [
            {"id": "R1", "name": "Early professional round", "date": "2026-07-25", "ties": 16, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "Round of 32", "date": "2026-10-28", "ties": 16, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-12-02", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-01-13", "ties": 4, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-03-03", "second_leg": "2027-04-07", "ties": 2, "legs": 2, "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-16", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Koning Boudewijnstadion", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "PO"},
    },
}

## The Belgian Super Cup: the Pro League champion against the Croky Cup winner
## at the champion's ground (a double sends the cup runner-up, a named Belgian
## exception). A level 90 minutes goes straight to penalties, no extra time.
## The seed freezes season one's pair; the rollover writes the venue from the host.
BELGIAN_SUPER_CUP = {
    "id": "BSC", "name": "Belgian Super Cup", "short_name": "BELGIAN SUPER CUP",
    "country": "Belgium", "prefix": "BSC-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": False},
        "season_start": "2026-07-31", "season_end": "2026-07-31",
        "entrants": {"F": 2},
        "rounds": [{"id": "F", "name": "Final", "date": "2026-07-31", "ties": 1, "legs": 1, "extra_time": False, "host": "draw", "regional": False}],
        "europe": {},
    },
}

## The Scottish Cup of the 2026/27 house cut: the ten tier-5 Highland/Lowland
## stubs plus the 10 Championship, 10 League One and 10 League Two clubs enter
## round one; the 12 Premiership clubs join at the round of 32. Six single-leg
## rounds, an open draw through the quarter-finals, neutral Hampden Park
## semi-finals and final, extra time then penalties throughout. The winner takes
## the UEL Q3 main-path place.
SCOTTISH_CUP = {
    "id": "SCUP", "name": "Scottish Cup", "short_name": "SCOTTISH CUP",
    "country": "Scotland", "prefix": "SCUP-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-11-28", "season_end": "2027-05-22",
        "entrants": {"R1": 40, "R32": 12},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-11-28", "ties": 20, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2027-01-16", "ties": 16, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2027-02-13", "ties": 8, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-03-06", "ties": 4, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-17", "ties": 2, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Hampden Park", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-22", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Hampden Park", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "Q3MP"},
    },
}

## The Scottish League Cup of the 2026/27 house cut: five League One clubs, the
## 10 Championship clubs and the seven non-UEFA Premiership clubs enter round
## one; the five UEFA-qualified Premiership clubs join at the round of 16.
## Five single-leg rounds, an open draw through the quarter-finals, neutral
## Hampden Park semi-finals and final, extra time then penalties throughout. No
## European slot; the group stage is deferred.
SCOTTISH_LEAGUE_CUP = {
    "id": "SLC", "name": "Scottish League Cup", "short_name": "SCOTTISH LEAGUE CUP",
    "country": "Scotland", "prefix": "SLC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-07-25", "season_end": "2026-12-13",
        "entrants": {"R1": 22, "R16": 5},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-07-25", "ties": 11, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-08-15", "ties": 8, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2026-09-23", "ties": 4, "legs": 1, "extra_time": True, "host": "draw", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2026-11-07", "ties": 2, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Hampden Park", "regional": False},
            {"id": "F", "name": "Final", "date": "2026-12-13", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Hampden Park", "regional": False},
        ],
        "europe": {},
    },
}

## The 74 lower-tier clubs that fill the Coupe de France's Round 8 alongside the
## 18 Ligue 2 sides. The seed ships no French third tier, so each is an identity
## and a rating band only. Tiers: 3 (National) through 6 (regional), evenly split
## north and south so the early rounds' regional pots stay balanced.
FRENCH_STUBS = [
    ('US Orléans', 'ORL', 'Orléans', 4, 'north', 66),
    ('FC Rouen', 'ROU', 'Rouen', 4, 'north', 66),
    ('AS Nancy', 'NAN', 'Nancy', 4, 'north', 66),
    ('Le Mans FC', 'LEM', 'Le Mans', 4, 'north', 66),
    ('US Boulogne', 'BOU', 'Boulogne', 4, 'north', 66),
    ('FC Gueugnon', 'GUE', 'Gueugnon', 4, 'north', 66),
    ('FC Sochaux', 'SOC', 'Sochaux', 4, 'north', 66),
    ('Verdun', 'VER', 'Verdun', 4, 'north', 66),
    ('Valenciennes', 'VAL', 'Valenciennes', 4, 'north', 66),
    ('Amiens SC', 'AMI', 'Amiens', 4, 'north', 66),
    ('AS Beauvais', 'BEA', 'Beauvais', 4, 'north', 66),
    ('Stade Briochin', 'BRI', 'Briochin', 4, 'north', 66),
    ('FC Chambly', 'CHA', 'Chambly', 4, 'north', 66),
    ('Paris 13 Atletico', 'P13', 'Paris', 4, 'north', 66),
    ('US Créteil', 'CRE', 'Créteil', 4, 'north', 66),
    ('Red Star FC', 'RSF', 'Saint-Ouen', 4, 'north', 66),
    ('FC Versailles', 'VSA', 'Versailles', 4, 'north', 66),
    ('Le Puy Foot', 'LPY', 'Le Puy', 4, 'south', 66),
    ('Aubagne FC', 'AUB', 'Aubagne', 4, 'south', 66),
    ('FC Martigues', 'MRT', 'Martigues', 4, 'south', 66),
    ('Nîmes Olympique', 'NIM', 'Nîmes', 4, 'south', 66),
    ('AS Cannes', 'CAN', 'Cannes', 4, 'south', 66),
    ('FC Sète', 'SET', 'Sète', 4, 'south', 66),
    ('Girondins de Bordeaux', 'BOR', 'Bordeaux', 4, 'south', 66),
    ('Pau FC', 'PAU', 'Pau', 4, 'south', 66),
    ('US Concarneau', 'CON', 'Concarneau', 4, 'south', 66),
    ('FC Villefranche', 'VIL', 'Villefranche', 4, 'south', 66),
    ('Lyon La Duchère', 'LDU', 'Lyon', 4, 'south', 66),
    ('SC Toulon', 'TOU', 'Toulon', 4, 'south', 66),
    ('AS Béziers', 'BEZ', 'Béziers', 4, 'south', 66),
    ('Hyères FC', 'HYE', 'Hyères', 4, 'south', 66),
    ('Jura Sud', 'JUR', 'Jura', 4, 'south', 66),
    ('Bergerac', 'BER', 'Bergerac', 5, 'south', 62),
    ('Angoulême', 'ANG', 'Angoulême', 5, 'south', 62),
    ('Les Herbiers', 'HER', 'Les Herbiers', 5, 'south', 62),
    ('Granville', 'GRN', 'Granville', 5, 'north', 62),
    ('Saint-Pryvé', 'SPY', 'Saint-Pryvé', 5, 'north', 62),
    ('Blois', 'BLO', 'Blois', 5, 'north', 62),
    ('Bourges', 'BGS', 'Bourges', 5, 'north', 62),
    ('Vierzon', 'VIE', 'Vierzon', 5, 'north', 62),
    ('Châteaubriant', 'CHT', 'Châteaubriant', 5, 'north', 62),
    ('Vannes', 'VAN', 'Vannes', 5, 'north', 62),
    ('Saint-Malo', 'SMA', 'Saint-Malo', 5, 'north', 62),
    ('Fleury', 'FLE', 'Fleury', 5, 'north', 62),
    ('Bobigny', 'BOB', 'Bobigny', 5, 'north', 62),
    ('Épinal', 'EPI', 'Épinal', 5, 'north', 62),
    ('Haguenau', 'HAG', 'Haguenau', 5, 'north', 62),
    ('Colmar', 'COL', 'Colmar', 5, 'north', 62),
    ('Thionville', 'THI', 'Thionville', 5, 'north', 62),
    ('Raon', 'RAO', 'Raon', 5, 'north', 62),
    ('Wasquehal', 'WAS', 'Wasquehal', 5, 'north', 62),
    ('Chantilly', 'CTY', 'Chantilly', 6, 'north', 58),
    ('Linars', 'LIN', 'Linars', 6, 'north', 58),
    ('Montélimar', 'MTL', 'Montélimar', 6, 'south', 58),
    ('Muret', 'MUR', 'Muret', 6, 'south', 58),
    ('Alès', 'ALS', 'Alès', 6, 'south', 58),
    ('Narbonne', 'NAR', 'Narbonne', 6, 'south', 58),
    ('Sète 34', 'S34', 'Sète', 6, 'south', 58),
    ('Canet', 'CNT', 'Canet', 6, 'south', 58),
    ('Rodez B', 'RDZ', 'Rodez', 6, 'south', 58),
    ('Albi', 'ALB', 'Albi', 6, 'south', 58),
    ('Carcassonne', 'CAR', 'Carcassonne', 6, 'south', 58),
    ('Castres', 'CST', 'Castres', 6, 'south', 58),
    ('Tarbes', 'TAR', 'Tarbes', 6, 'south', 58),
    ('Lourdes', 'LOU', 'Lourdes', 6, 'south', 58),
    ('Auch', 'AUC', 'Auch', 6, 'south', 58),
    ('Colomiers', 'CMI', 'Colomiers', 6, 'south', 58),
    ('Blagnac', 'BLG', 'Blagnac', 6, 'south', 58),
    ('Balma', 'BAL', 'Balma', 6, 'south', 58),
    ('Toulouse Métropole', 'TMT', 'Toulouse', 6, 'south', 58),
    ('Cognac', 'COG', 'Cognac', 6, 'south', 58),
    ('Bassin d\'Arcachon', 'ARC', 'Arcachon', 6, 'south', 58),
    ('Stade Bordelais', 'STB', 'Bordeaux', 6, 'south', 58),
    ('US Lège-Cap-Ferret', 'LGF', 'Lège', 6, 'south', 58),
]

## The Turkiye Kupasi of the 2026/27 house cut: a 54-club pure single-leg
## knockout with no group stage. The 16 lower-tier stubs enter round one (8
## ties), the 20 1. Lig clubs join round two and the 18 Super Lig clubs enter
## the round of 32. The lower-tier club hosts through the semi-finals, every
## tie plays extra time then penalties, and the final is neutral at the Ataturk
## Olympic Stadium. The winner takes the UEL play-off place. Season one carries
## the temporary cup foreign exemption (Sim issue #1881).
TURKIYE_KUPASI = {
    "id": "TK", "name": "Türkiye Kupası", "short_name": "TURKIYE KUPASI",
    "country": "Turkey", "prefix": "TK-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-11-03", "season_end": "2027-05-30",
        "entrants": {"R1": 16, "R2": 20, "R32": 18},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-11-03", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "Second round", "date": "2026-12-02", "ties": 14, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2027-01-13", "ties": 16, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2027-02-10", "ties": 8, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-03-03", "ties": 4, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-14", "ties": 2, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-30", "ties": 1, "legs": 1, "extra_time": True, "host": "neutral", "venue": "Atatürk Olympic Stadium", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "PO"},
    },
}

## The Turkish Super Cup (Super Kupa): a four-team January tournament playing
## its semi-finals at Konya Buyuksehir Stadium and Gaziantep Stadium and its
## final at the Ataturk Olympic Stadium. Ordered slots are [TSL 1st, TSL 2nd,
## TK Winner, TK Runner-up]; semi-finals pair Slot 1 v Slot 4 and Slot 3 v Slot 2.
## Every tie plays extra time then penalties.
TURKISH_SUPER_CUP = {
    "id": "TSK", "name": "Süper Kupa", "short_name": "SUPER KUPA",
    "country": "Turkey", "prefix": "TSK-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2027-01-13", "season_end": "2027-01-17",
        "entrants": {"SF": 4},
        "rounds": [
            {"id": "SF", "name": "Semi-finals", "date": "2027-01-13", "ties": 2, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Konya Büyükşehir Stadium",
             "second_venue": "Gaziantep Stadium", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-01-17", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Atatürk Olympic Stadium",
             "regional": False},
        ],
        "europe": {},
    },
}

## The Greek Football Cup (Kypello Elladas) of the 2026/27 house cut: a 50-club
## pure knockout. The 23 lower-tier stubs and the 13 eligible Super League 2
## clubs (B-teams excluded) enter round one (18 ties); the 14 Super League 1
## clubs join at the round of 32. Single-leg ties through the quarter-finals
## with the lower-tier club hosting, two-leg semi-finals (higher seed hosts the
## second leg, no away goals), and a neutral final at the Olympic Stadium
## (OAKA) in Athens. Extra time then penalties throughout. The winner takes
## Greece's UEL play-off place.
GREEK_FOOTBALL_CUP = {
    "id": "GFC", "name": "Greek Football Cup", "short_name": "GREEK CUP",
    "country": "Greece", "prefix": "GFC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-09-16", "season_end": "2027-05-16",
        "entrants": {"R1": 36, "R32": 14},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-09-16", "ties": 18, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2026-10-28", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-12-02", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-01-14", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-02-11", "second_leg": "2027-03-04",
             "ties": 2, "legs": 2, "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-16", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Olympic Stadium (OAKA)",
             "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "PO"},
    },
}

## The Greek Super Cup: August single-leg curtain-raiser, Super League 1
## champion against the Greek Football Cup winner (a domestic double sends the
## cup runner-up) at the Olympic Stadium (OAKA). Extra time then penalties.
## Season one freezes AEK Athens against OFI Crete.
GREEK_SUPER_CUP = {
    "id": "GSC", "name": "Greek Super Cup", "short_name": "GREEK SUPER CUP",
    "country": "Greece", "prefix": "GSC-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-08", "season_end": "2026-08-08",
        "entrants": {"F": 2},
        "rounds": [
            {"id": "F", "name": "Final", "date": "2026-08-08", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Olympic Stadium (OAKA)",
             "regional": False},
        ],
        "europe": {},
    },
}

## The MOL Cup of the 2026/27 house cut: a 48-club pure single-leg knockout. The
## 18 lower-tier stubs and the 14 eligible Chance Národní Liga clubs (B-teams
## excluded) enter round one (16 ties); the 16 Chance Liga clubs join at the
## round of 32. Lower-tier hosting through the semi-finals, extra time then
## penalties throughout, and a neutral final at Fortuna Arena (Eden) in Prague.
## The winner takes Czechia's UEL play-off place. No Czech Super Cup — that
## competition was discontinued in 2015.
MOL_CUP = {
    "id": "CZC", "name": "MOL Cup", "short_name": "MOL CUP",
    "country": "Czechia", "prefix": "CZC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-12", "season_end": "2027-05-19",
        "entrants": {"R1": 32, "R32": 16},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-08-12", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2026-09-23", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-10-28", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-03", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-07", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-19", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Fortuna Arena",
             "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "PO"},
    },
}

## The ÖFB-Cup of the 2026/27 house cut: a 64-club pure single-leg knockout in
## which every club enters round one (32 ties) — the 40 Regionalliga stubs, the
## 12 eligible 2. Liga clubs (the four B-teams excluded) and the 12 Bundesliga
## clubs. Lower-tier hosting through the semi-finals, extra time then penalties
## throughout, and a neutral final at the Wörthersee Stadion in Klagenfurt. The
## winner takes Austria's UEL Q3 main-path place. No Austrian Supercup — that
## competition was discontinued in 2004.
OFB_CUP = {
    "id": "OFC", "name": "ÖFB-Cup", "short_name": "ÖFB-CUP",
    "country": "Austria", "prefix": "OFC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-07-18", "season_end": "2027-05-01",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-07-18", "ties": 32, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Second round", "date": "2026-09-23", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-10-28", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-03", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-07", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-01", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Wörthersee Stadion",
             "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "Q3MP"},
    },
}


## The NM Cupen on its 2025/26+ August-May calendar (#1907, DR-20261219-01): a
## 64-club pure single-leg knockout with every club in round one (32 ties) --
## the 16 Eliteserien clubs, the 16 OBOS-ligaen clubs and 32 PostNord-ligaen
## stubs. Lower-tier hosting through the semi-finals, extra time then penalties
## throughout, and a neutral final at Ullevaal Stadion, Oslo. The winner takes
## Norway's UEL play-off place. No Norwegian Super Cup: Mesterfinalen has been
## inactive since 2018.
NM_CUPEN = {
    "id": "NMC", "name": "NM Cupen", "short_name": "NM CUPEN",
    "country": "Norway", "prefix": "NMC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-19", "season_end": "2027-05-09",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-08-19", "ties": 32, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2026-09-23", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-10-28", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-03-17", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-14", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-09", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Ullevaal Stadion",
             "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "PO"},
    },
}

## Puchar Polski of the 2026/27 house cut (#1902): a 64-club pure single-leg
## knockout in which every club enters round one (32 ties) -- the 18 Ekstraklasa
## clubs, the 18 I liga clubs and 28 II/III liga stubs. Lower-tier hosting
## through the semi-finals, extra time then penalties throughout, and a neutral
## final at PGE Narodowy in Warsaw. The winner takes Poland's UEL Q3 main-path
## place.
PUCHAR_POLSKI = {
    "id": "PP", "name": "Puchar Polski", "short_name": "PUCHAR POLSKI",
    "country": "Poland", "prefix": "PP-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-09-23", "season_end": "2027-05-02",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-09-23", "ties": 32, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2026-10-28", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-12-02", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-24", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-07", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-02", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "PGE Narodowy",
             "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "Q3MP"},
    },
}

## Superpuchar Polski (#1902): August single-leg curtain-raiser hosted at the
## Ekstraklasa champion's ground (JCS/BSC pattern), straight to penalties after
## 90 minutes (no extra time). Season one freezes Lech Poznań vs Jagiellonia
## Białystok.
SUPERPUCHAR_POLSKI = {
    "id": "SPP", "name": "Superpuchar Polski", "short_name": "SUPERPUCHAR POLSKI",
    "country": "Poland", "prefix": "SPP-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": False, "et_extra_opportunity": False},
        "season_start": "2026-08-08", "season_end": "2026-08-08",
        "entrants": {"F": 2},
        "rounds": [
            {"id": "F", "name": "Final", "date": "2026-08-08", "ties": 1, "legs": 1,
             "extra_time": False, "host": "champion", "regional": False},
        ],
        "europe": {},
    },
}

## The Australia Cup (DR-20261222-03, #2257): a 32-club open-draw single-leg
## knockout from the Round of 32 -- the ten Australian A-League Men clubs, the
## Australian Championship winner (South Melbourne) and 21 member-federation
## qualifiers. New Zealand's two A-League clubs are not eligible. A lower-league
## club hosts an A-League club through the semi-finals (same tier: first drawn
## hosts), extra time then penalties throughout, and a neutral final at AAMI
## Park, Melbourne. No Australian Super Cup; the AFC place is display-only.
AUSTRALIA_CUP = {
    "id": "AUC", "name": "Australia Cup", "short_name": "AUSTRALIA CUP",
    "country": "Australia", "prefix": "AUC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-07-22", "season_end": "2026-10-10",
        "cycle": "australia",
        "entrants": {"R32": 32},
        "rounds": [
            {"id": "R32", "name": "Round of 32", "date": "2026-07-22", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-08-11", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2026-08-20", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2026-09-15", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2026-10-10", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "AAMI Park, Melbourne",
             "regional": False},
        ],
        "europe": {},
        "afc": {"competition": "ACL2", "round": "GS"},
    },
}

## The Emperor's Cup (DR-20261222-07, #2279): 64 clubs on the European cycle.
## The 20 J1 and 20 J2 clubs, the 20 J3 `JPN-*` stubs and the 4 prefectural
## `JPN-*` stubs all enter round 1. Six single-match rounds, extra time then
## penalties, the lower-tier club hosts through the semi-finals and the final is
## in early December at MUFG Stadium, before J1's winter break. The winner's
## ACL Two place is display-only.
EMPERORS_CUP = {
    "id": "EMPC", "name": "Emperor's Cup", "short_name": "EMPEROR'S CUP",
    "country": "Japan", "prefix": "EMPC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-19", "season_end": "2026-12-09",
        "cycle": "europe",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-08-19", "ties": 32, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "Second round", "date": "2026-08-26", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-10-07", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2026-10-21", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2026-11-18", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2026-12-09", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "MUFG Stadium, Tokyo",
             "regional": False},
        ],
        "europe": {},
        "afc": {"competition": "ACL2", "round": "GS"},
    },
}

## The J.League YBC Levain Cup (DR-20261222-07): all 20 J1, 20 J2 and the 20
## J3 stubs. A three-round 1st Round takes 60 clubs down to 8; the four byes
## (the previous J1 1st-4th while no Asian club competition runs) join in its
## second round. The Prime Round has single-leg quarter- and semi-finals and a
## single-match final at MUFG Stadium.
LEVAIN_CUP = {
    "id": "LEVC", "name": "J.League YBC Levain Cup", "short_name": "LEVAIN CUP",
    "country": "Japan", "prefix": "LEVC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-09-02", "season_end": "2027-05-08",
        "cycle": "europe",
        "entrants": {"R1": 56, "R2": 4},
        "byes": {"round": "R2", "count": 4, "from": "J1L", "places": [1, 2, 3, 4]},
        "rounds": [
            {"id": "R1", "name": "1st Round - first round", "date": "2026-09-02", "ties": 28,
             "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "1st Round - second round", "date": "2026-09-29", "ties": 16,
             "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R3", "name": "1st Round - third round", "date": "2026-10-28", "ties": 8,
             "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2026-11-11",
             "ties": 4, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-03-24",
             "ties": 2, "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-08", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "MUFG Stadium, Tokyo",
             "regional": False},
        ],
        "europe": {},
    },
}

## The Korea Cup (DR-20261222-08, #2285): 32 clubs inside South Korea's own
## calendar year. The six `KOR-*` stubs, the 14 K League 2 clubs and the 12
## K League 1 clubs all enter the round of 32; five single-leg rounds run from
## March to the November final. Extra time then penalties, the lower-tier club
## hosts through the semi-finals and the final is at Seoul World Cup Stadium.
## The winner's ACL Two place is display-only.
KOREA_CUP = {
    "id": "KORC", "name": "Korea Cup", "short_name": "KOREA CUP",
    "country": "South Korea", "prefix": "KORC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-03-07", "season_end": "2026-11-21",
        "cycle": "korea",
        "entrants": {"R32": 32},
        "rounds": [
            {"id": "R32", "name": "Round of 32", "date": "2026-03-07", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-05-13", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2026-07-01", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2026-08-19", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2026-11-21", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Seoul World Cup Stadium, Seoul",
             "regional": False},
        ],
        "europe": {},
        "afc": {"competition": "ACL2", "round": "GS"},
    },
}

## The Svenska Cupen (#2364): all 64 Swedish clubs open in
## round 1 -- the 16 Allsvenskan clubs, the 16 Superettan clubs and the 32
## Ettan stubs. Single-leg ties throughout, the lower-tier club hosts through
## the semi-finals, extra time then penalties, and the neutral final is at
## Strawberry Arena in Solna on the European August-May calendar. The winner
## enters UEL Q2. No Swedish Super Cup; Svenska Supercupen ended after 2015.
SWEDEN_CUP = {
    "id": "SVC", "name": "Svenska Cupen", "short_name": "SVENSKA CUPEN",
    "country": "Sweden", "prefix": "SVC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-12", "season_end": "2027-05-13",
        "cycle": "europe",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-08-12", "ties": 32, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2026-09-16", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-10-21", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-03-10", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-14", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-13", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Strawberry Arena, Solna",
             "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "Q2"},
    },
}

## The DBU Pokalen (DR-20261223-01, #2358): 58 clubs in a staggered bracket.
## The 34 `DEN-*` stubs, the 12 Betinia Liga clubs and the bottom six Superliga
## clubs open in round 1 (52 clubs); the top six Superliga clubs join in round
## 2 (32 clubs). Rounds 1, 2 and the round of 16 are single leg with lower-tier
## hosting; the quarter-finals and semi-finals are two-legged with draw
## hosting; the final is neutral at Parken on Ascension Day. Extra time then
## penalties. No Danish Super Cup.
DBU_POKALEN = {
    "id": "DBP", "name": "DBU Pokalen", "short_name": "DBU POKALEN",
    "country": "Denmark", "prefix": "DBP-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-05", "season_end": "2027-05-06",
        "cycle": "europe",
        "entrants": {"R1": 52, "R2": 6},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-08-05", "ties": 26,
             "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R2", "name": "Second round", "date": "2026-09-02", "ties": 16,
             "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-10-07", "ties": 8,
             "legs": 1, "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-10",
             "second_leg": "2027-02-17", "ties": 4, "legs": 2, "extra_time": True,
             "host": "draw", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-04-14",
             "second_leg": "2027-04-21", "ties": 2, "legs": 2, "extra_time": True,
             "host": "draw", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-06", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Parken", "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "Q2"},
    },
}

## The Swiss Cup (DR-20261225-21, #2555): all 64 Swiss clubs open in round 1 --
## the 12 Super League clubs, the nine non-LIE Challenge League clubs and the
## 43 SUI-* stubs. Single-leg ties throughout, the lower-tier club hosts through
## the semi-finals, extra time then penalties, and the neutral final is at
## Stadion Wankdorf in Bern on 6 June 2027. FC Vaduz (association LIE) is
## excluded; the winner enters UEL Q2. No Swiss Super Cup.
SWISS_CUP = {
    "id": "SC", "name": "Swiss Cup", "short_name": "SWISS CUP",
    "country": "Switzerland", "prefix": "SC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-14", "season_end": "2027-06-06",
        "cycle": "europe",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-08-14", "ties": 32, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2026-10-16", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-12-01", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-02-02", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-05-01", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-06-06", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Stadion Wankdorf, Bern",
             "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "Q2"},
    },
}

## The Israel State Cup (DR-20261226-01, #2564): all 64 clubs open in round 1 --
## the 14 Ligat Ha'Al clubs, the 16 Liga Leumit clubs and the 34 lower-tier
## ISR-* stubs. Single-leg ties throughout, the lower-tier club hosts through
## the semi-finals, extra time then penalties, and the neutral final is at
## Teddy Stadium, Jerusalem. The winner enters Israel's UEL Q2 place.
ISRAEL_STATE_CUP = {
    "id": "ISC", "name": "Israel State Cup", "short_name": "ISRAEL STATE CUP",
    "country": "Israel", "prefix": "ISC-", "kind": "cup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-09-15", "season_end": "2027-05-20",
        "cycle": "europe",
        "entrants": {"R1": 64},
        "rounds": [
            {"id": "R1", "name": "First round", "date": "2026-09-15", "ties": 32, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R32", "name": "Round of 32", "date": "2026-10-27", "ties": 16, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "R16", "name": "Round of 16", "date": "2026-12-08", "ties": 8, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "QF", "name": "Quarter-finals", "date": "2027-01-12", "ties": 4, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "SF", "name": "Semi-finals", "date": "2027-03-16", "ties": 2, "legs": 1,
             "extra_time": True, "host": "lower", "regional": False},
            {"id": "F", "name": "Final", "date": "2027-05-20", "ties": 1, "legs": 1,
             "extra_time": True, "host": "neutral", "venue": "Teddy Stadium, Jerusalem",
             "regional": False},
        ],
        "europe": {"competition": "UEL", "round": "Q2"},
    },
}

## The Israel Super Cup (DR-20261226-01, #2564): one match at the Ligat Ha'Al
## champion's ground on 15 August 2026 in season one. Champion v State Cup
## winner, extra time then penalties, no European place. Season one freezes
## Hapoel Be'er Sheva v Maccabi Tel Aviv.
ISRAEL_SUPER_CUP = {
    "id": "ISSC", "name": "Israel Super Cup", "short_name": "ISRAEL SUPER CUP",
    "country": "Israel", "prefix": "ISSC-", "kind": "supercup",
    "rules": {
        "bench": {"named": 9, "changes": 5, "stoppages": 3,
                  "et_extra_sub": True, "et_extra_opportunity": True},
        "season_start": "2026-08-15", "season_end": "2026-08-15",
        "cycle": "europe",
        "entrants": {"F": 2},
        "rounds": [
            {"id": "F", "name": "Final", "date": "2026-08-15", "ties": 1, "legs": 1,
             "extra_time": True, "host": "champion", "regional": False},
        ],
        "europe": {},
    },
}

CUPS = {c["id"]: c for c in (FA_CUP, CARABAO_CUP, COMMUNITY_SHIELD, COPA_DEL_REY, SUPERCOPA,
                             DFB_POKAL, DFL_SUPERCUP, COPPA_ITALIA, SUPERCOPPA_ITALIANA,
                             KNVB_BEKER, JOHAN_CRUIJFF_SCHAAL, COUPE_DE_FRANCE,
                             TROPHEE_DES_CHAMPIONS, TACA_DE_PORTUGAL, TACA_DA_LIGA,
                             SUPERTACA, CROKY_CUP, BELGIAN_SUPER_CUP, SCOTTISH_CUP,
                             SCOTTISH_LEAGUE_CUP, TURKIYE_KUPASI, TURKISH_SUPER_CUP,
                             GREEK_FOOTBALL_CUP, GREEK_SUPER_CUP, MOL_CUP, OFB_CUP,
                             NM_CUPEN, PUCHAR_POLSKI, SUPERPUCHAR_POLSKI, AUSTRALIA_CUP,
                             EMPERORS_CUP, LEVAIN_CUP, KOREA_CUP, DBU_POKALEN, SWEDEN_CUP,
                             SWISS_CUP, ISRAEL_STATE_CUP, ISRAEL_SUPER_CUP)}

## Season one's results, by club name so a refresh can rename a club without
## moving its prior slot. The Community Shield pairs the 2025-26 champion with
## the FA Cup winner; the DFL-Supercup pairs the double winner with the league
## runner-up; the Supercopa is the four-team field and its fixed semi-finals;
## the Supercoppa pairs the double winner with the Serie A runner-up.
PRIORS = {
    "CS": {"entrants": ["Arsenal", "Manchester City"], "host": "Arsenal"},
    "DFLS": {"entrants": ["Borussia Dortmund", "Bayern Munich"], "host": "Borussia Dortmund"},
    "SCE": {
        "entrants": ["Barcelona", "Atlético Madrid", "Real Sociedad", "Real Madrid"],
        "semi_finals": [["Barcelona", "Atlético Madrid"], ["Real Sociedad", "Real Madrid"]],
    },
    "SCI": {"entrants": ["Internazionale", "Napoli"], "host": "Napoli"},
    "JCS": {"entrants": ["PSV Eindhoven", "Go Ahead Eagles"], "host": "PSV Eindhoven"},
    "TDC": {"entrants": ["Paris Saint-Germain", "Lens"], "host": "Paris Saint-Germain"},
    "SCO": {"entrants": ["Sporting CP", "Benfica"], "host": "Sporting CP"},
    "TDL": {"entrants": ["Sporting CP", "Benfica", "FC Porto", "Braga", "Vitória de Guimaraes",
                         "Santa Clara", "Torreense", "Vizela"]},
    "CC": {"early": ["Kortrijk", "Lommel"]},
    "BSC": {"entrants": ["Club Brugge", "Union Saint-Gilloise"], "host": "Club Brugge"},
    "TSK": {
        "entrants": ["Galatasaray", "Fenerbahçe", "Trabzonspor", "Beşiktaş"],
        "semi_finals": [["Galatasaray", "Beşiktaş"], ["Trabzonspor", "Fenerbahçe"]],
    },
    "GSC": {"entrants": ["AEK Athens", "OFI Crete"], "host": "AEK Athens"},
    "SPP": {"entrants": ["Lech Poznań", "Jagiellonia Białystok"], "host": "Lech Poznań"},
    "ISSC": {"entrants": ["Hapoel Be'er Sheva", "Maccabi Tel Aviv"],
             "host": "Hapoel Be'er Sheva"},
}

## Entry pools for the cups that draw on the shipped leagues. A role is the
## round a club enters. The Carabao's 9/11 Premier League split is the 2026-27
## European field, and the four lowest League Two clubs play the preliminary
## round.
PL_EUROPE = ["Arsenal", "Manchester City", "Manchester United", "Aston Villa",
             "Liverpool", "AFC Bournemouth", "Sunderland", "Crystal Palace", "Brighton & Hove Albion"]

## The Coppa Italia's frozen 2026/27 splits: the four Serie B clubs of the real
## preliminary round, and the eight seeded Serie A clubs that wait for the round
## of 16 (the 2025/26 holders Internazionale and the league's ranked 2-8).
CI_PRELIMINARY = ["Vicenza", "Ascoli", "Arezzo", "Benevento"]
CI_SEEDS = ["Internazionale", "Napoli", "AS Roma", "Como", "AC Milan", "Juventus",
            "Atalanta", "Bologna"]

ENGLISH_STUBS = [
    ('Macclesfield', 'MAC', 'Macclesfield', 6, 'north', 55),
    ('Weston-super-Mare', 'WES', 'Weston', 6, 'south', 55),
    ('Buxton', 'BUX', 'Buxton', 6, 'north', 55),
    ('Chelmsford City', 'CCH', 'Chelmsford', 6, 'south', 55),
    ('Slough Town', 'STL', 'Slough', 6, 'south', 55),
    ('Scarborough Athletic', 'SAC', 'Scarborough', 6, 'north', 55),
    ('Dorking Wanderers', 'DWO', 'Dorking', 6, 'south', 55),
    ('Hemel Hempstead Town', 'HHT', 'Hemel', 6, 'south', 55),
]

GERMAN_STUBS = [
    ('VfL Osnabrück', 'OSN', 'Osnabrück', 3, 'north', 64),
    ('FC Energie Cottbus', 'ECN', 'Cottbus', 3, 'south', 64),
    ('Rot-Weiss Essen', 'REO', 'Essen', 3, 'north', 64),
    ('MSV Duisburg', 'DUI', 'Duisburg', 3, 'south', 64),
    ('SV Waldhof Mannheim', 'WMA', 'Mannheim', 4, 'north', 58),
    ('TSV 1860 Munich', 'MUN', 'Munich', 4, 'south', 58),
    ('FC Würzburger Kickers', 'WKR', 'Kickers', 4, 'north', 58),
    ('VSG Altglienicke', 'ALT', 'Altglienicke', 4, 'south', 58),
    ('VfB Krieschow', 'KRI', 'Krieschow', 4, 'north', 58),
    ('SV Hemelingen', 'HEM', 'Hemelingen', 4, 'south', 58),
    ('Hamburg-Eimsbütteler Ballspiel-Club', 'HBA', 'Ballspiel-Club', 4, 'north', 58),
    ('SV Wehen Wiesbaden', 'WWE', 'Wiesbaden', 4, 'south', 58),
    ('SC St. Tönis 11/20', 'STT', 'Tönis', 4, 'north', 58),
    ('SSV Jeddeloh', 'JED', 'Jeddeloh', 4, 'south', 58),
    ('Lüneburger SK Hansa', 'LSH', 'Hansa', 4, 'north', 58),
    ('FC Hansa Rostock', 'HRA', 'Rostock', 4, 'south', 58),
    ('FC Viktoria Köln', 'VKI', 'Köln', 4, 'north', 58),
    ('SV Eintracht Trier 05', 'ETI', 'Trier', 4, 'south', 58),
    ('1. FC Saarbrücken', 'SAA', 'Saarbrücken', 4, 'north', 58),
    ('FC Erzgebirge Aue', 'EAR', 'Aue', 4, 'south', 58),
    ('Hallescher FC', 'HAL', 'Hallescher', 4, 'north', 58),
    ('1. FC Phönix Lübeck', 'PLH', 'Lübeck', 4, 'south', 58),
    ('Bahlinger SC', 'BAH', 'Bahlinger', 4, 'north', 58),
    ('TSV Schott Mainz', 'SMC', 'Mainz', 4, 'south', 58),
    ('FC Carl Zeiss Jena', 'CZJ', 'Jena', 4, 'north', 58),
    ('SC Verl', 'VER', 'Verl', 4, 'south', 58),
    ('Westfalia Rhynern', 'WRE', 'Rhynern', 4, 'north', 58),
    ('SG Sonnenhof Großaspach', 'SGO', 'Großaspach', 4, 'south', 58),
]

SPANISH_STUBS = [
    ('UB Conquense', 'CON', 'Conquense', 5, 'south', 57),
    ('CD Coria', 'COR', 'Coria', 5, 'south', 57),
    ('Elche CF Ilicitano', 'EIL', 'Ilicitano', 5, 'south', 57),
    ('CF Intercity', 'INT', 'Intercity', 5, 'south', 57),
    ('Orihuela CF', 'ORI', 'Orihuela', 5, 'south', 57),
    ('CD Quintanar del Rey', 'QDR', 'Rey', 5, 'south', 57),
    ('UD Socuéllamos', 'SOC', 'Socuéllamos', 5, 'south', 57),
    ('UD Las Palmas Atlético', 'LPA', 'Atlético', 5, 'south', 57),
    ('CD Tenerife B', 'TBE', 'B', 5, 'south', 57),
    ('RSD Alcalá', 'ALC', 'Alcalá', 5, 'south', 57),
    ('CF Fuenlabrada', 'FUE', 'Fuenlabrada', 5, 'south', 57),
    ('Getafe CF B', 'GBE', 'B', 5, 'south', 57),
    ('Águilas FC', 'GUI', 'Águilas', 5, 'south', 57),
    ('UD Almería B', 'ABL', 'B', 5, 'south', 57),
    ('CA Antoniano', 'ANT', 'Antoniano', 5, 'south', 57),
    ('Atlético Malagueño', 'AMT', 'Malagueño', 5, 'south', 57),
    ('CD Estepona FS', 'EST', 'Estepona', 5, 'south', 57),
    ('CD Extremadura', 'EXT', 'Extremadura', 5, 'south', 57),
    ('Real Jaén', 'RJE', 'Jaén', 5, 'south', 57),
    ('Linares Deportivo', 'LDI', 'Deportivo', 5, 'south', 57),
    ('Arenas Club de Getxo', 'ACD', 'Getxo', 3, 'north', 66),
    ('CD Arenteiro', 'ARE', 'Arenteiro', 3, 'north', 66),
    ('Real Avilés Industrial', 'RAI', 'Industrial', 3, 'north', 66),
    ('Barakaldo CF', 'BAR', 'Barakaldo', 3, 'north', 66),
    ('Bilbao Athletic', 'BAI', 'Athletic', 3, 'north', 66),
    ('CP Cacereño', 'CAC', 'Cacereño', 3, 'north', 66),
    ('RC Celta Fortuna', 'CFE', 'Fortuna', 3, 'north', 66),
    ('CD Guadalajara', 'GUA', 'Guadalajara', 3, 'north', 66),
    ('CD Lugo', 'LUG', 'Lugo', 3, 'north', 66),
    ('Mérida AD', 'MRI', 'Mérida', 3, 'north', 66),
    ('CA Osasuna B', 'OBS', 'B', 3, 'north', 66),
    ('Ourense CF', 'OUR', 'Ourense', 3, 'north', 66),
    ('SD Ponferradina', 'PON', 'Ponferradina', 3, 'north', 66),
    ('Pontevedra CF', 'PON', 'Pontevedra', 3, 'north', 66),
    ('Racing de Ferrol', 'RDF', 'Ferrol', 3, 'north', 66),
    ('Real Madrid Castilla', 'RMC', 'Castilla', 3, 'north', 66),
    ('CF Talavera de la Reina', 'TDL', 'Reina', 3, 'north', 66),
    ('Unionistas de Salamanca CF', 'UDS', 'Salamanca', 3, 'north', 66),
    ('Zamora CF', 'ZAM', 'Zamora', 3, 'north', 66),
    ('AD Alcorcón', 'ALC', 'Alcorcón', 3, 'south', 66),
    ('Algeciras CF', 'ALG', 'Algeciras', 3, 'south', 66),
    ('Antequera CF', 'ANT', 'Antequera', 3, 'south', 66),
    ('Atlético Madrileño', 'AMT', 'Madrileño', 3, 'south', 66),
    ('Atlético Sanluqueño CF', 'AST', 'Sanluqueño', 3, 'south', 66),
    ('Betis Deportivo', 'BDE', 'Deportivo', 3, 'south', 66),
    ('FC Cartagena', 'CAR', 'Cartagena', 3, 'south', 66),
    ('CD Eldense', 'ELD', 'Eldense', 3, 'south', 66),
    ('CE Europa', 'EUR', 'Europa', 3, 'south', 66),
    ('Gimnàstic de Tarragona', 'GDT', 'Tarragona', 3, 'south', 66),
    ('Hércules CF', 'HRC', 'Hércules', 3, 'south', 66),
    ('UD Ibiza', 'IBI', 'Ibiza', 3, 'south', 66),
    ('Juventud de Torremolinos CF', 'JDT', 'Torremolinos', 3, 'south', 66),
    ('Marbella FC', 'MAR', 'Marbella', 3, 'south', 66),
    ('Real Murcia', 'RME', 'Murcia', 3, 'south', 66),
    ('CE Sabadell FC', 'SAB', 'Sabadell', 3, 'south', 66),
    ('Sevilla Atlético', 'SAE', 'Atlético', 3, 'south', 66),
    ('SD Tarazona', 'TAR', 'Tarazona', 3, 'south', 66),
    ('CD Teruel', 'TER', 'Teruel', 3, 'south', 66),
    ('Villarreal CF B', 'VBI', 'B', 3, 'south', 66),
    ('Atlético Astorga FC', 'AAT', 'Astorga', 4, 'north', 62),
    ('Real Ávila CF', 'REA', 'Ávila', 4, 'north', 62),
    ('Bergantiños CF', 'BER', 'Bergantiños', 4, 'north', 62),
    ('Burgos CF Promesas', 'BPU', 'Promesas', 4, 'north', 62),
    ('Coruxo FC', 'COR', 'Coruxo', 4, 'north', 62),
    ('Deportivo Fabril', 'DFE', 'Fabril', 4, 'north', 62),
    ('Gimnástica Segoviana CF', 'GSI', 'Segoviana', 4, 'north', 62),
    ('UP Langreo', 'LAN', 'Langreo', 4, 'north', 62),
    ('CD Lealtad', 'LEA', 'Lealtad', 4, 'north', 62),
    ('Marino de Luanco', 'MDL', 'Luanco', 4, 'north', 62),
    ('CD Numancia', 'NUM', 'Numancia', 4, 'north', 62),
    ('UD Ourense', 'OUR', 'Ourense', 4, 'north', 62),
    ('Rayo Cantabria', 'RCA', 'Cantabria', 4, 'north', 62),
    ('Real Oviedo Vetusta', 'ROV', 'Vetusta', 4, 'north', 62),
    ('Salamanca CF UDS', 'SUA', 'UDS', 4, 'north', 62),
    ('UD Sámano', 'SMA', 'Sámano', 4, 'north', 62),
    ('SD Sarriana', 'SAR', 'Sarriana', 4, 'north', 62),
    ('Real Valladolid Promesas', 'RVP', 'Promesas', 4, 'north', 62),
    ('CD Alfaro', 'ALF', 'Alfaro', 4, 'north', 62),
    ('Deportivo Aragón', 'DAE', 'Aragón', 4, 'north', 62),
    ('CD Ebro', 'EBR', 'Ebro', 4, 'north', 62),
    ('SD Ejea', 'EJE', 'Ejea', 4, 'north', 62),
    ('SD Logroñés', 'LOG', 'Logroñés', 4, 'north', 62),
    ('UD Logroñés', 'LOG', 'Logroñés', 4, 'north', 62),
    ('UD Mutilvera', 'MUT', 'Mutilvera', 4, 'north', 62),
    ('Náxara CD', 'NXA', 'Náxara', 4, 'north', 62),
    ('CD Tudelano', 'TUD', 'Tudelano', 4, 'north', 62),
    ('Utebo FC', 'UTE', 'Utebo', 4, 'north', 62),
    ('Deportivo Alavés B', 'DAB', 'B', 4, 'north', 62),
    ('SD Amorebieta', 'AMO', 'Amorebieta', 4, 'north', 62),
    ('CD Basconia', 'BAS', 'Basconia', 4, 'north', 62),
    ('SD Beasain', 'BEA', 'Beasain', 4, 'north', 62),
    ('SD Eibar B', 'EBI', 'B', 4, 'north', 62),
    ('Gernika Club', 'GCE', 'Club', 4, 'north', 62),
    ('Real Unión', 'RUE', 'Unión', 4, 'north', 62),
    ('Sestao River Club', 'SRC', 'Club', 4, 'north', 62),
    ('CE Atlètic Lleida', 'ALT', 'Lleida', 4, 'south', 62),
    ('CD Alcoyano', 'ALC', 'Alcoyano', 4, 'south', 62),
    ('CE Andratx', 'AND', 'Andratx', 4, 'south', 62),
    ('CD Atlético Baleares', 'ABT', 'Baleares', 4, 'south', 62),
    ('UD Barbastro', 'BAR', 'Barbastro', 4, 'south', 62),
    ('CD Castellón B', 'CBA', 'B', 4, 'south', 62),
    ('Girona FC B', 'GBI', 'B', 4, 'south', 62),
    ('CD Ibiza Islas Pitiusas', 'IIP', 'Pitiusas', 4, 'south', 62),
    ('UE Olot', 'OLO', 'Olot', 4, 'south', 62),
    ('UD Poblense', 'POB', 'Poblense', 4, 'south', 62),
    ('UE Porreres', 'POR', 'Porreres', 4, 'south', 62),
]

## The four Serie C clubs of the real 2026/27 preliminary round. The seed ships
## no Italian third tier, so the Coppa's lower pool is an identity and a band.
ITALIAN_STUBS = [
    ('Catania', 'CTA', 'Catania', 3, 'south', 65),
    ('Potenza', 'POT', 'Potenza', 3, 'south', 65),
    ('Ravenna', 'RAV', 'Ravenna', 3, 'north', 65),
    ('Union Brescia', 'BRE', 'Brescia', 3, 'north', 65),
]

## The 26 amateur clubs that top the KNVB Beker's 38 domestic entrants up to the
## real 64-club bracket. The seed ships no Dutch amateur tier, so each is an
## identity and a rating band only; the beker's cut follows the issue.
DUTCH_STUBS = [
    ('AFC Amsterdam', 'AFC', 'Amsterdam', 4, 'north', 58),
    ("AFC 't Gooi", 'TGO', 'Naarden', 4, 'north', 55),
    ('VV Katwijk', 'KAT', 'Katwijk', 4, 'south', 58),
    ('Quick Boys', 'QBO', 'Katwijk', 4, 'south', 56),
    ('Rijnsburgse Boys', 'RIJ', 'Rijnsburg', 4, 'south', 56),
    ('HHC Hardenberg', 'HHC', 'Hardenberg', 4, 'north', 56),
    ('SV Spakenburg', 'SPA', 'Spakenburg', 4, 'north', 57),
    ('AFC IJsselmeervogels', 'IJS', 'Spakenburg', 4, 'north', 55),
    ('ACV Assen', 'ACV', 'Assen', 4, 'north', 53),
    ('DOVO', 'DOV', 'Veenendaal', 4, 'north', 54),
    ('Excelsior Maassluis', 'EMA', 'Maassluis', 4, 'south', 53),
    ('FC Lisse', 'LIS', 'Lisse', 4, 'south', 52),
    ('GVVV', 'GVV', 'Veenendaal', 4, 'north', 54),
    ('Harkemase Boys', 'HAR', 'Harkema', 4, 'north', 52),
    ('VV Noordwijk', 'NOO', 'Noordwijk', 4, 'south', 52),
    ('BVV Barendrecht', 'BAR', 'Barendrecht', 4, 'south', 53),
    ('SV Kozakken Boys', 'KOZ', 'Werkendam', 4, 'south', 54),
    ('VV Sint Bavo', 'BAV', 'Noordwijkerhout', 4, 'south', 51),
    ('FC Rijnvogels', 'RVG', 'Katwijk', 4, 'south', 51),
    ('Sportlust \'46', 'SPO', 'Woerden', 4, 'north', 51),
    ('VV SteDoCo', 'SDC', 'Hoornaar', 4, 'south', 50),
    ('USV Hercules', 'HER', 'Utrecht', 4, 'north', 52),
    ('VVOG', 'VOG', 'Harderwijk', 4, 'north', 50),
    ('SV Urk', 'URK', 'Urk', 4, 'north', 52),
    ('VV Eemdijk', 'EEM', 'Bunschoten', 4, 'north', 50),
    ('SV Blauw Geel \'38', 'BLA', 'Veghel', 4, 'south', 50),
]


## Synthetic squad names for stubs. Real enough to read on a team sheet, and
## deliberately plain: a stub is an identity, not a licensed roster.
NAME_POOLS = {
    "England": {
        "first": ["J.", "H.", "C.", "L.", "M.", "D.", "S.", "R.", "A.", "T.", "B.", "K.", "N.", "P.", "E.", "O."],
        "last": ["Smith", "Taylor", "Brown", "Wilson", "Davies", "Evans", "Thomas", "Roberts", "Walker", "Wright", "Robinson", "Thompson", "Hughes", "Green", "Hall", "Wood", "Harris", "Clarke", "Baker", "Turner", "Hill", "Moore", "Cooper", "Ward"],
    },
    "Spain": {
        "first": ["A.", "J.", "M.", "C.", "D.", "P.", "L.", "S.", "R.", "E.", "F.", "I.", "N.", "G.", "V.", "Ó."],
        "last": ["García", "Martínez", "López", "Sánchez", "Pérez", "Gómez", "Fernández", "Ruiz", "Díaz", "Moreno", "Álvarez", "Romero", "Alonso", "Gutiérrez", "Navarro", "Torres", "Domínguez", "Vázquez", "Ramos", "Gil", "Serrano", "Blanco", "Molina", "Morales"],
    },
    "Germany": {
        "first": ["L.", "M.", "J.", "T.", "S.", "N.", "F.", "D.", "P.", "K.", "A.", "B.", "C.", "E.", "H.", "R."],
        "last": ["Müller", "Schmidt", "Schneider", "Fischer", "Weber", "Meyer", "Wagner", "Becker", "Hoffmann", "Schulz", "Koch", "Richter", "Klein", "Wolf", "Neumann", "Schwarz", "Zimmermann", "Braun", "Krüger", "Hartmann", "Lange", "Werner", "Krause", "Lehmann"],
    },
    "Italy": {
        "first": ["A.", "M.", "G.", "L.", "F.", "D.", "S.", "R.", "P.", "E.", "N.", "C.", "V.", "T.", "M.", "A."],
        "last": ["Rossi", "Russo", "Ferrari", "Esposito", "Bianchi", "Romano", "Colombo", "Ricci", "Marino", "Greco", "Bruno", "Gallo", "Conti", "De Luca", "Costa", "Giordano", "Mancini", "Rizzo", "Lombardi", "Moretti", "Barbieri", "Fontana", "Santoro", "Mariani"],
    },
    "Netherlands": {
        "first": ["J.", "D.", "B.", "S.", "M.", "L.", "T.", "R.", "K.", "N.", "P.", "W.", "G.", "H.", "F.", "V."],
        "last": ["de Jong", "Jansen", "de Vries", "van den Berg", "van Dijk", "Bakker", "Janssen", "Visser", "Smit", "Meijer", "de Boer", "Mulder", "de Groot", "Bos", "Vos", "Peters", "Hendriks", "van Leeuwen", "Dekker", "Brouwer", "de Wit", "Dijkstra", "Smits", "de Graaf"],
    },
    "France": {
        "first": ["A.", "L.", "M.", "T.", "J.", "N.", "C.", "P.", "G.", "R.", "E.", "S.", "B.", "H.", "F.", "Y."],
        "last": ["Martin", "Bernard", "Dubois", "Thomas", "Robert", "Richard", "Petit", "Durand", "Leroy", "Moreau", "Simon", "Laurent", "Lefèvre", "Michel", "Garcia", "David", "Bertrand", "Roux", "Vincent", "Fournier", "Morel", "Girard", "André", "Mercier"],
    },
    "Portugal": {
        "first": ["A.", "J.", "M.", "R.", "D.", "P.", "L.", "S.", "N.", "F.", "G.", "T.", "C.", "B.", "E.", "V."],
        "last": ["Silva", "Santos", "Ferreira", "Pereira", "Oliveira", "Costa", "Rodrigues", "Martins", "Jesus", "Sousa", "Fernandes", "Gonçalves", "Gomes", "Lopes", "Marques", "Alves", "Almeida", "Ribeiro", "Pinto", "Carvalho", "Teixeira", "Moreira", "Correia", "Mendes"],
    },
    "Belgium": {
        "first": ["A.", "J.", "M.", "L.", "D.", "S.", "T.", "R.", "K.", "N.", "P.", "W.", "G.", "H.", "B.", "V."],
        "last": ["Peeters", "Janssens", "Maes", "Jacobs", "Willems", "Claes", "Goossens", "Wouters", "De Smet", "Vermeulen", "De Clercq", "Dubois", "Lambert", "Dupont", "Martens", "De Wit", "Segers", "Van Damme", "Verhoeven", "De Vos", "Aerts", "Cools", "Hermans", "Michiels"],
    },
    "Scotland": {
        "first": ["C.", "F.", "L.", "R.", "E.", "K.", "S.", "G.", "B.", "D.", "M.", "A.", "I.", "N.", "P.", "T."],
        "last": ["MacLeod", "Campbell", "Stewart", "Robertson", "Fraser", "Murray", "Sinclair", "Hamilton", "Douglas", "Wallace", "Buchanan", "Ferguson", "Mackenzie", "Cameron", "Grant", "Burns", "Morrison", "Paterson", "Reid", "Ross", "Henderson", "Munro", "Currie", "Dunbar"],
    },
    "Turkey": {
        "first": ["E.", "K.", "Y.", "O.", "H.", "C.", "M.", "A.", "B.", "U.", "F.", "D.", "T.", "S.", "G.", "I."],
        "last": ["Yılmaz", "Demir", "Kaya", "Öztürk", "Şahin", "Çelik", "Yıldız", "Yıldırım", "Özdemir", "Arslan", "Doğan", "Kılıç", "Aslan", "Çetin", "Kara", "Koç", "Kurt", "Özkan", "Şimşek", "Polat", "Aydın", "Erdoğan", "Güneş", "Bulut"],
    },
    "Greece": {
        "first": ["A.", "G.", "D.", "N.", "K.", "M.", "P.", "S.", "T.", "V.", "I.", "L.", "C.", "E.", "Y.", "O."],
        "last": ["Papadopoulos", "Nikolaou", "Georgiou", "Ioannou", "Dimitriou", "Christou", "Constantinou", "Andreou", "Antoniou", "Michael", "Petrou", "Savva", "Vasiliou", "Kyriakou", "Charalambous", "Economou", "Theodorou", "Alexiou", "Panayiotou", "Stylianou", "Lambrou", "Mavrou", "Sophocleous", "Zachariou"],
    },
    "Norway": {
        "first": ["O.", "M.", "K.", "S.", "J.", "E.", "H.", "A.", "T.", "L.", "F.", "B.", "R.", "V.", "P.", "I."],
        "last": ["Hansen", "Johansen", "Olsen", "Larsen", "Andersen", "Pedersen", "Nilsen", "Kristiansen", "Jensen", "Karlsen", "Johnsen", "Pettersen", "Eriksen", "Berg", "Haugen", "Hagen", "Johannessen", "Andreassen", "Jacobsen", "Dahl", "Jørgensen", "Halvorsen", "Henriksen", "Lund"],
    },
    "Czechia": {
        "first": ["J.", "M.", "T.", "P.", "L.", "D.", "A.", "K.", "V.", "R.", "O.", "S.", "F.", "B.", "N.", "H."],
        "last": ["Novák", "Svoboda", "Novotný", "Dvořák", "Černý", "Procházka", "Kučera", "Veselý", "Horák", "Němec", "Marek", "Pokorný", "Pospíšil", "Hájek", "Jelínek", "Král", "Růžička", "Beneš", "Fiala", "Sedláček", "Doležal", "Zeman", "Kolář", "Navrátil"],
    },
    "Austria": {
        "first": ["L.", "M.", "D.", "F.", "J.", "S.", "T.", "P.", "A.", "N.", "K.", "B.", "C.", "R.", "G.", "V."],
        "last": ["Gruber", "Huber", "Wagner", "Bauer", "Pichler", "Moser", "Steiner", "Mayer", "Hofer", "Leitner", "Berger", "Fuchs", "Eder", "Fischer", "Schmid", "Winkler", "Weber", "Schwarz", "Maier", "Schneider", "Reiter", "Mayr", "Schmidt", "Wimmer"],
    },
    "Poland": {
        "first": ["K.", "M.", "P.", "J.", "T.", "A.", "Ł.", "D.", "S.", "R.", "B.", "W.", "F.", "O.", "N.", "H."],
        "last": ["Nowak", "Kowalski", "Wiśniewski", "Wójcik", "Kowalczyk", "Kamiński", "Lewandowski", "Zieliński", "Szymański", "Woźniak", "Dąbrowski", "Kozłowski", "Jankowski", "Mazur", "Wojciechowski", "Kwiatkowski", "Krawczyk", "Kaczmarek", "Piotrowski", "Grabowski", "Zając", "Pawłowski", "Michalski", "Król"],
    },
    "Sweden": {
        "first": ["A.", "E.", "O.", "L.", "M.", "K.", "S.", "J.", "H.", "F.", "N.", "G.", "T.", "V.", "D.", "P."],
        "last": ["Andersson", "Johansson", "Karlsson", "Nilsson", "Eriksson", "Larsson", "Olsson", "Persson", "Svensson", "Gustafsson", "Pettersson", "Jonsson", "Jansson", "Hansson", "Bengtsson", "Jönsson", "Lindberg", "Jakobsson", "Magnusson", "Olofsson", "Lindström", "Lindqvist", "Bergström", "Holm"],
    },
    "Switzerland": {
        "first": ["L.", "M.", "N.", "S.", "J.", "A.", "F.", "C.", "D.", "T.", "R.", "P.", "K.", "E.", "B.", "G."],
        "last": ["Müller", "Meier", "Schmid", "Keller", "Weber", "Huber", "Schneider", "Meyer", "Steiner", "Fischer", "Wagner", "Gerber", "Brunner", "Baumann", "Frei", "Zimmermann", "Moser", "Widmer", "Wyss", "Graf", "Roth", "Bühler", "Suter", "Hofer"],
    },
    "Israel": {
        "first": ["Y.", "D.", "O.", "M.", "A.", "R.", "E.", "N.", "S.", "T.", "I.", "L.", "G.", "H.", "K.", "B."],
        "last": ["Cohen", "Levi", "Mizrahi", "Peretz", "Bitov", "Dahan", "Avraham", "Malka", "Azoulay", "Biton", "Ben David", "Haddad", "Maman", "Shalom", "Ohad", "Barkan", "Gabay", "Hadad", "Buzaglo", "Abu Fani", "Khoury", "Zoabi", "Amar", "Ben Haim"],
    },
    "Denmark": {
        "first": ["A.", "M.", "L.", "E.", "J.", "C.", "N.", "S.", "P.", "F.", "R.", "T.", "K.", "H.", "V.", "O."],
        "last": ["Nielsen", "Jensen", "Hansen", "Pedersen", "Andersen", "Christensen", "Larsen", "Sørensen", "Rasmussen", "Jørgensen", "Petersen", "Madsen", "Kristensen", "Olsen", "Thomsen", "Poulsen", "Johansen", "Møller", "Mortensen", "Knudsen", "Jakobsen", "Simonsen", "Svendsen", "Lund"],
    },
    "Colombia": {
        "first": ["J.", "A.", "C.", "D.", "S.", "L.", "M.", "F.", "R.", "E.", "Y.", "K.", "B.", "W.", "H.", "N."],
        "last": ["Rodríguez", "Gómez", "González", "Martínez", "García", "López", "Hernández", "Sánchez", "Ramírez", "Pérez", "Díaz", "Muñoz", "Rojas", "Moreno", "Jiménez", "Vargas", "Castro", "Mosquera", "Valencia", "Cuadrado", "Palacios", "Arias", "Zapata", "Cardona"],
    },
    "Uruguay": {
        "first": ["F.", "M.", "N.", "S.", "G.", "D.", "R.", "A.", "J.", "L.", "B.", "C.", "E.", "P.", "T.", "V."],
        "last": ["Rodríguez", "González", "Fernández", "Pérez", "López", "Martínez", "Silva", "Suárez", "Sosa", "Méndez", "Pereira", "Álvarez", "Cabrera", "Núñez", "Olivera", "Píriz", "Correa", "Acosta", "Benítez", "Viera", "Vecino", "Torres", "De León", "Araújo"],
    },
    "Ecuador": {
        "first": ["J.", "C.", "A.", "B.", "K.", "E.", "M.", "D.", "L.", "F.", "P.", "R.", "S.", "W.", "G.", "Y."],
        "last": ["Caicedo", "Estupiñán", "Hincapié", "Plata", "Valencia", "Preciado", "Mena", "Arboleda", "Quiñónez", "Cortez", "Castillo", "Mendoza", "Angulo", "Ortiz", "Chalá", "Rodríguez", "Vera", "Montaño", "Sornoza", "Ibarra", "Méndez", "Palacios", "Torres", "Gruezo"],
    },
    "Chile": {
        "first": ["A.", "C.", "D.", "F.", "G.", "J.", "M.", "B.", "P.", "R.", "S.", "T.", "V.", "E.", "L.", "N."],
        "last": ["González", "Muñoz", "Rojas", "Díaz", "Pérez", "Soto", "Contreras", "Silva", "Martínez", "Sepúlveda", "Morales", "Rodríguez", "López", "Fuentes", "Hernández", "Torres", "Araya", "Flores", "Espinoza", "Valenzuela", "Castillo", "Tapia", "Reyes", "Vidal"],
    },
    "Australia": {
        "first": ["J.", "M.", "L.", "T.", "B.", "D.", "C.", "N.", "A.", "R.", "S.", "K.", "H.", "E.", "O.", "W."],
        "last": ["Smith", "Jones", "Williams", "Brown", "Wilson", "Taylor", "Nguyen", "Johnson", "Martin", "White", "Anderson", "Walker", "Thompson", "Thomas", "Kelly", "Ryan", "Papadopoulos", "Rossi", "Kennedy", "Murphy", "Campbell", "Mitchell", "Lee", "Harris"],
    },
    "Japan": {
        "first": ["H.", "K.", "Y.", "T.", "S.", "R.", "D.", "S.", "M.", "N.", "J.", "A.", "Ko.", "Ta.", "Yu.", "Ka."],
        "last": ["Sato", "Suzuki", "Takahashi", "Tanaka", "Watanabe", "Ito", "Yamamoto", "Nakamura", "Kobayashi", "Kato", "Yoshida", "Yamada", "Sasaki", "Yamaguchi", "Matsumoto", "Inoue", "Kimura", "Hayashi", "Shimizu", "Yamazaki", "Mori", "Ikeda", "Hashimoto", "Ishikawa"],
    },
    "South Korea": {
        "first": ["M.", "S.", "D.", "Y.", "J.", "H.", "T.", "W.", "K.", "C.", "B.", "G.", "I.", "Ji.", "Ha.", "Se."],
        "last": ["Kim", "Lee", "Park", "Choi", "Jung", "Kang", "Cho", "Yoon", "Jang", "Lim", "Han", "Oh", "Seo", "Shin", "Kwon", "Hwang", "Ahn", "Song", "Jeon", "Hong", "Yoo", "Ko", "Moon", "Yang"],
    },
}


## North/south bands for the early rounds that split their draw. The seed has
## cities, not coordinates, so a curated city set is the band: a club whose city
## is listed plays in the northern section. Midlands cities sit north, which
## keeps the two sections balanced; the Copa's La Liga clubs use the same idea.
NORTH_CITIES = {
    "Manchester", "Liverpool", "Leeds", "Newcastle", "Sunderland", "Hull",
    "Blackburn", "Bolton", "Burnley", "Middlesbrough", "Preston", "Sheffield",
    "Stoke-on-Trent", "West Bromwich", "Wolverhampton", "Wrexham", "Blackpool",
    "Bradford", "Doncaster", "Huddersfield", "Stockport", "Wigan", "Accrington",
    "Birkenhead", "Chesterfield", "Crewe", "Fleetwood", "Grimsby", "Oldham",
    "Rochdale", "Rotherham", "Salford", "Shrewsbury", "Walsall", "York",
    "Barrow-in-Furness", "Carlisle", "Gateshead", "Halifax", "Harrogate",
    "Hartlepool", "Scunthorpe", "Kidderminster", "Solihull", "Tamworth",
    "Mansfield", "Nottingham", "Derby", "Leicester", "Birmingham", "Coventry",
    "Burton-upon-Trent, Staffordshire", "Lincoln", "Boston, Lincolnshire",
    "Northampton", "Peterborough",
}

SPANISH_NORTH = {
    "A Coruña", "Barcelona", "Bilbao", "Getafe", "Madrid", "Pamplona",
    "San Sebastián", "Santander", "Valencia", "Vigo", "Villarreal", "Vitoria-Gasteiz",
}

## The Dutch beker does not split its draw by region, so this set only feeds the
## club row's display region: the cities north of the great rivers read north.
DUTCH_NORTH_CITIES = {
    "Amsterdam", "Alkmaar", "Heerenveen", "Groningen", "Enschede", "Zwolle",
    "Nijmegen", "Utrecht", "Leeuwarden", "Assen", "Emmen", "Almelo", "Deventer",
    "Kerkrade", "Sittard", "Venlo", "Rotterdam", "Den Haag", "Breda", "Tilburg",
    "Eindhoven", "Helmond", "Waalwijk", "Dordrecht", "Barendrecht",
}

## The Coupe de France's early rounds split the draw north and south. The seed
## knows cities, not coordinates, so a curated set is the band: the cities north
## of the Loire read north, the rest south.
FRENCH_NORTH_CITIES = {
    "Paris", "Saint-Ouen", "Versailles", "Créteil", "Chambly", "Beauvais",
    "Amiens", "Rouen", "Le Havre", "Caen", "Brest", "Rennes", "Saint-Malo",
    "Vannes", "Briochin", "Concarneau", "Laval", "Le Mans", "Orléans", "Blois",
    "Bourges", "Vierzon", "Châteaubriant", "Nantes", "Angers", "Reims",
    "Nancy", "Metz", "Thionville", "Verdun", "Valenciennes", "Lens", "Lille",
    "Boulogne", "Dunkerque", "Wasquehal", "Chantilly", "Bobigny", "Fleury",
    "Épinal", "Haguenau", "Colmar", "Raon", "Dijon", "Sochaux", "Belfort",
}
