# Marking constraints

The defending instructions' named invariants: how the marking choice sets the
pickup band, what a high press trigger changes, and the closed values the board
and dugout may use. The machine view is `data/marking_constraints.json`; this
page mirrors the wiki page of the same name, so both move in the same change.

The marking side reads its own instruction. A `man` side picks up a target at
30 m; every other side, including a missing or unknown value, uses 26 m. A
`high` press trigger adds 4 m of travel, a second presser away from the own
third, and an outlet shade in the opponent's build-up third.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-MARK-01 | The pickup radius is 30 m when the defending side marks `man`, and 26 m otherwise, including missing or unknown values. | A, B |
| C-MARK-02 | `high` adds 4 m of press travel, a two-presser budget at ball depth 35 m or more, and cover shading above 60 m; `standard` matches an absent value. | A, B |
| C-MARK-03 | The live style exposes both board instructions; invalid and no-op writes are rejected, and a save/load round trip keeps both. | A, B |
| C-MARK-04 | Every kickoff board and dugout call uses only `standard`/`high` and `zonal`/`man`, obeys the three-change cap, and replays under the same seed. | A, B |

There is no tier C: the facts are value mappings, single-tick inequalities and
call-site contracts, so an Alloy model would only restate the oracle.

## Checker

```bash
python tools/constraints/check.py --domain marking --check --print-summary
python tools/constraints/check.py --domain marking --plants --print-summary
python tools/constraints/check.py --domain marking --oracle scripts/sim/shared/marking_constraints.gd
```

Tier A is `MarkingConstraints.audit`, dispatched from `MatchMarking.band`, the
block plan's press pass, the cover shade and `Tactics.apply`, behind the
test-only `enabled` switch. Tier B is `tests/test_marking_fuzz.gd`.

## For agents

- Registry: `data/marking_constraints.json`; mirror: this page.
- Plants: `data/marking_plants.json`.
- Oracle: `scripts/sim/match_engine/marking_constraints.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
