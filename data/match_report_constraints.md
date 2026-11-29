# Match report constraints

The AUTO match report's named invariants: what a synthetic report must always
hold true once it is written from a scoreline, a seed and a selection. This page
is the prose view. The machine view is `data/match_report_constraints.json`, and
this file is the wiki page's mirror, so both move in the same change. The checker
`python tools/check_match_report_constraints.py --check --print-summary` fails
when an ID is on one side and not the other, when an ID repeats, when an entry
has neither tiers nor a deferral, or when a tier is not A, B or C.

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |

| ID | Meaning | Tiers |
|----|---------|-------|
| C-MATCH-01 | A penalty goal carries no assist. | A, B |
| C-MATCH-02 | An assist is never the scorer of the same goal. | A, B |
| C-MATCH-03 | Every event names a player from that side's selection. | A, B |
| C-MATCH-04 | Every event minute sits in the legal window: 1 to 90, or 1 to 120 when the tie played extra time, and a minute after 90 belongs only to a goal or its assist. | A, B |
| C-MATCH-05 | Extra-time goals are stamped after 90, regulation goals stay within 90, and the goal events number the leg score including extra time. | B |
| C-MATCH-06 | The same seed rebuilds the same report, including penalty tags. | B |
| C-MATCH-07 | A player has at most one exit minute; a red and an injury on one player share the earlier minute and both survive. | A, B |
| C-MATCH-08 | No goal, assist or booking names a player at or after their exit minute. | A, B |

## The defects this domain fixes

- Extra-time goals are stamped after 90, so a tie that went past regulation
  reads as one. Regulation goals stay on 1 to 90.
- A red card and an injury on the same player both survive. The player leaves at
  the earlier minute, and both the ban and the injury follow.

## Plant corpus

`data/match_report_plants.json` names every known-defect plant once: `name`,
`expected` `C-*` ids, `scope` and `sql`. A plant flagged `miss` is the must-miss
control: its SQL touches no checked row, so it must never report its id.
`--plants` fails when a plant id is absent from the registry, a scope is unknown,
or the corpus holds no control.

## Where the rules live

- The report builder: `scripts/sim/league/match_events.gd`.
- The cup and continental legs that add extra time: `LeagueCupTie.simulate`.
- The season loop that records the report: `LeagueSeasonSim`.
- The report store: `scripts/data/league_report.gd`.

## For agents

- Registry: `data/match_report_constraints.json`; mirror: this page.
- Checker: `python tools/check_match_report_constraints.py --check
  --print-summary`, `--plants`, `--oracle
  scripts/sim/league/match_report_constraints.gd`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
