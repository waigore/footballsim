# Match report constraints

The synthetic AUTO report's facts that a player reads back: the per-goal clips
beside the report. This page is the prose view. The machine view is
`data/match_report_constraints.json`, and this file is the wiki page's mirror,
so both move in the same change. The checker
`python tools/check_match_report_constraints.py --check --print-summary` fails
when an ID is on one side and not the other, when an ID repeats, when an entry
has neither tiers nor a deferral, or when a tier is not A or B.

The clips are built from the report's goal events, so the clips and the
scoreline are two views of one match. The domain checks the two agree; it does
not restate the goal-scoring rules the report builder owns.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-MATCH-01 | A played fixture holds one clip per goal event, and the clips run in minute order. | A, B |
| C-MATCH-02 | A played fixture's clip count equals the saved score's goals. | A, B |
| C-MATCH-03 | The running score on the last clip is the saved score. | A, B |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |

## The drift this domain fixes

`LeagueHighlights.store_auto` walks the goal events and counts a home and away
score from those rows alone. The saved score is written by the report path
before the clips exist. When a goal event is short, the clips are short too, and
nothing compared the two. The oracle reads the committed fixture, its events and
its clips after the store, so a fixture whose clip list and scoreline disagree is
reported by id. The report builder's own rules — the goal count, the legal
minutes, the cards and the absences — are other issues; this domain only checks
that the clips agree with whatever the report holds.

## Checker

```bash
python tools/check_match_report_constraints.py --check --print-summary
python tools/check_match_report_constraints.py --plants --print-summary
python tools/check_match_report_constraints.py --oracle scripts/sim/league/match_report_constraints.gd
python tools/check_match_report_constraints.py --self-test
```

## Plants

`data/match_report_plants.json` is the corpus of known-defect plants: a stable
`name`, its expected `C-*` id, a `scope` and `sql`. A plant flagged `miss` is
the must-miss control: its SQL touches no checked column, so it must never
report its id. `--plants` fails on a plant id missing from the registry, an
unknown scope, or a corpus with no control plant.

## Where the rules live

- Goals, assists and cards in a synthetic report: [Season](season).
- How a clip is drawn from a goal: [Season](season) (clips).

## For agents

- Registry: `data/match_report_constraints.json`; mirror: this page.
- Checker: `python tools/check_match_report_constraints.py --check`,
  `--plants`, `--oracle scripts/sim/league/match_report_constraints.gd`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
