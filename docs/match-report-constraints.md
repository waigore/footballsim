# Match report constraints

The AUTO match report's named invariants live in one machine-readable registry,
`data/match_report_constraints.json`, and one prose page that mirrors the wiki:
`data/match_report_constraints.md`. Both move in the same change.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-MATCH-01", "text": "…", "tiers": ["A", "B"], "scope": "report"}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$`, the family token is `MATCH`, and it is unique.
- `tiers` is a subset of `A`, `B`, `C` — the runtime oracle, the seeded fuzz and
  the Alloy model. Empty `tiers` requires `deferred.unblocked_by`.
- Scopes are `report` (event set) and `clips` (goal-clip parity with the score).

Thirteen predicates: penalty/assist/selection/window/extra-time/replay/exit/
after-exit/second-yellow/one-yellow (`C-MATCH-01`…`10`), plus one clip per goal
event in minute order (`C-MATCH-11`), clip count equals the saved score
(`C-MATCH-12`), and the running score on the last clip equals the saved score
(`C-MATCH-13`).

## Checker

```bash
python tools/check_match_report_constraints.py --check --print-summary
python tools/check_match_report_constraints.py --plants --print-summary
python tools/check_match_report_constraints.py --oracle scripts/sim/league/match_report_constraints.gd
python tools/check_match_report_constraints.py --alloy tools/formal/match_report/model.als
python tools/check_match_report_constraints.py --self-test
```

`--check` fails when an ID is on one side and not the other, an ID repeats, an
entry has neither tiers nor a deferral, a tier is not A/B/C, or the family token
is wrong. `--oracle` reads the oracle's `DEFERRED` table and fails closed when it
disagrees with the registry. `--alloy` requires every tier-C id the model declares
to exist in the registry and every tier-C predicate to be declared.

CI runs `--self-test`, `--check`, `--plants`, `--oracle` and `--alloy` as
`match-report-constraints-lint` (tier 1, ≤5 s). `tools/check_alloy.py
--broken-from data/match_report_plants.json` proves the model and its broken
variants on CI tier 2. `tests/test_match_report_fuzz.gd` is Tier B (tier 2).

## Plants

`data/match_report_plants.json` is the corpus of known-defect plants: a stable
`name`, its expected `C-*` id, a `scope` and `sql`. A plant flagged `miss` is
the must-miss control: its SQL touches no checked row, so it must never report
its id. `--plants` fails on a plant id missing from the registry, an unknown
scope, or a corpus with no control plant.

## Dispatch

The oracle exposes `MatchReportConstraints.scan("report"|"clips")`, an inert
`after_report()`, and `after_clips(fixture_id)` gated by `audit_enabled`.
`LeagueHighlights.store_auto` calls `after_clips` after the clips are stored.

## Wiki

The wiki page `Match report constraints` is the prose source of truth;
`data/match_report_constraints.md` is its mirror so the tier-1 gate can compare
them offline.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
The registry is the machine view.
