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

The domain has thirteen predicates: a penalty carries no assist (`C-MATCH-01`), an
assist is never the scorer (`C-MATCH-02`), every event names a player from that
side (`C-MATCH-03`), every minute is in the legal window and a minute after 90
belongs only to a goal or its assist (`C-MATCH-04`),
extra-time goals are stamped after 90 and the goal count matches the leg score
(`C-MATCH-05`), the same seed rebuilds the same report (`C-MATCH-06`), a player
has one exit minute and a red plus an injury both survive (`C-MATCH-07`), no
event names an exited player (`C-MATCH-08`), a second yellow is a red send-off
with an earlier booking and it removes the player (`C-MATCH-09`), a report
carries at most one yellow per player (`C-MATCH-10`), and the goal clips agree
with the report: one clip per goal event in minute order (`C-MATCH-11`), a clip
count equal to the saved score's goals (`C-MATCH-12`), and a running score on
the last clip equal to the saved score (`C-MATCH-13`).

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

`data/match_report_plants.json` is the corpus of known-defect plants: a stable
`name`, its expected `C-*` id, a `scope` and `sql`. A plant flagged `miss` is
the must-miss control: its SQL touches no checked row, so it must never report
its id. `--plants` fails on a plant id missing from the registry, an unknown
scope, or a corpus with no control plant.

## Dispatch

The oracle exposes `MatchReportConstraints.scan("report")` and an inert
`after_report()` gated by `audit_enabled`, plus `scan("clips")` and an inert
`after_clips(fixture_id)` that `LeagueHighlights.store_auto` calls after it
stores the clips. `MatchReportClips` holds the clip checks over the committed
fixture, its events and its clips. The tests call `scan` directly on a seeded
save; the dispatch hook can be armed once the shared commit point lands.

## Wiki

The wiki page `Match report constraints` is the prose source of truth;
`data/match_report_constraints.md` is its mirror so the tier-1 gate can compare
them offline.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
The registry is the machine view.
