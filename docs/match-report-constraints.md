# Match report constraints

The auto match report's named invariants live in `data/match_report_constraints.json`,
mirrored by `data/match_report_constraints.md` and the wiki; both move together.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-MATCH-01", "text": "…", "tiers": ["A", "B"], "scope": "report"}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$`, the family token is `MATCH`, and it is unique.
- `tiers` uses `A`, `B`, `C` (runtime oracle, seeded fuzz, Alloy); empty tiers
  require `deferred.unblocked_by`.

## The predicates

Report scope proves a penalty carries no assist (`C-MATCH-01`), an assist is
never the scorer (`C-MATCH-02`), every event names a player from that side except
an own-goal row from the other side (`C-MATCH-03`), every minute is in the legal
window and after 90 only a goal or its assist (`C-MATCH-04`), extra-time goals
land after 90 with the goal count matching the leg (`C-MATCH-05`), the same seed
rebuilds the report (`C-MATCH-06`), one exit minute with a red and an injury both
surviving (`C-MATCH-07`), no event naming an exited player (`C-MATCH-08`), a
second yellow as a red with an earlier booking (`C-MATCH-09`), at most one yellow
per player (`C-MATCH-10`), and goal events numbering the saved score
(`C-MATCH-14`). `C-MATCH-28` keeps a persisted own goal a `kind='goal'` row with
`own_goal=1`, never a penalty, under the benefiting club, naming an opposing
defender whose tally does not rise, with any assist on the same fixture, minute
and club.

`C-MATCH-29` allows a summary-only result only when it kicked off before the
save's opening date, or when it belongs to a `detail = 'fast'` competition with
no auto-Full override (the fixture is not watched and neither club is followed).
Every summary-only result carries no goal events and no clips.

Clips scope proves one clip per goal event (`C-MATCH-11`), count equal to the
saved score (`C-MATCH-12`), and minute order whose running score ends on the
saved score (`C-MATCH-13`). Two more cover a played play-off, play-out or
relegation leg: the league or cup report (`C-MATCH-15`) and the unchanged tie
winner (`C-MATCH-16`).

## Checker

```bash
python tools/constraints/check.py --domain match_report --check --print-summary
python tools/constraints/check.py --domain match_report --plants --print-summary
python tools/constraints/check.py --domain match_report --oracle scripts/sim/league/match_report_constraints.gd
python tools/constraints/check.py --domain match_report --alloy tools/formal/match_report/model.als
python tools/constraints/check.py --domain match_report --self-test
```

`--check` fails on ID mismatch, repeats, missing tiers/deferral, invalid tiers,
or a wrong family token. `--oracle` fails closed when `DEFERRED` disagrees with
the registry; `--alloy` requires every tier-C predicate declared.

CI runs `--self-test`, `--check`, `--plants`, `--oracle` and `--alloy` as
`match-report-constraints-lint` (tier 1, ≤5 s). `tools/formal/alloy_check.py
--broken-from data/match_report_plants.json` proves the model and its broken
variants on CI tier 2.

## Plants

`data/match_report_plants.json` is the known-defect corpus: `name`, expected
`C-*` id, `scope` and `sql`. A `miss` control touches no checked row and must
never report its id. `--plants` fails on an unknown id or scope, or a missing
control.

## Dispatch

`MatchReportConstraints.scan("report"|"clips")` plus inert `after_report()` /
`after_clips(fixture_id)` gated by `audit_enabled`. Facade owns registry;
`MatchReportEventChecks` events/cards, `MatchReportTieChecks` tie legs,
`MatchReportClips` clips. Tests call `scan` on a seeded save.

## Wiki

The wiki page `Match report constraints` is the prose source of truth; the data
page is its mirror so the tier-1 gate can compare them offline.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
The registry is the machine view.
