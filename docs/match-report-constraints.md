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

The domain has sixteen predicates. Report scope proves a penalty carries no
assist (`C-MATCH-01`), an assist is never the scorer (`C-MATCH-02`), every event
names a player from that side (`C-MATCH-03`), every minute is in the legal window
with a minute after 90 belonging only to a goal or its assist (`C-MATCH-04`),
extra-time goals stamped after 90 with goal count matching the leg score
(`C-MATCH-05`), the same seed rebuilding the same report (`C-MATCH-06`), one exit
minute with a red plus an injury both surviving (`C-MATCH-07`), no event naming
an exited player (`C-MATCH-08`), a second yellow as a red send-off with an
earlier booking (`C-MATCH-09`), at most one yellow per player (`C-MATCH-10`),
and every played fixture's goal events numbering its saved score (`C-MATCH-14`).
Clips scope proves one clip per goal event (`C-MATCH-11`), clip count equal to
the saved score (`C-MATCH-12`), and clips in minute order whose running score
ends on the saved score (`C-MATCH-13`). Two more cover a played play-off,
play-out or relegation tie leg: it writes the same full report as a league or cup
fixture (`C-MATCH-15`), and the report never changes the tie winner
(`C-MATCH-16`).

Report scope checks `match_event` rows; clips scope reads `league_fixture` and
`goal_highlight` for played fixtures against the saved score.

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
variants on CI tier 2.

## Plants

`data/match_report_plants.json` is the known-defect corpus: a stable `name`, its
expected `C-*` id, a `scope` and `sql`. A `miss` plant is the must-miss control:
its SQL touches no checked row, so it must never report its id. `--plants` fails
on a plant id missing from the registry, an unknown scope, or no control plant.

## Dispatch

`MatchReportConstraints.scan("report"|"clips")` plus inert `after_report()` /
`after_clips(fixture_id)` gated by `audit_enabled`. The facade owns the registry;
`MatchReportEventChecks` holds the event and card checks, `MatchReportTieChecks`
the tie legs and `MatchReportClips` the clips. Tests call `scan` on a seeded save.

## Wiki

The wiki page `Match report constraints` is the prose source of truth;
`data/match_report_constraints.md` is its mirror so the tier-1 gate can compare
them offline.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
The registry is the machine view.
