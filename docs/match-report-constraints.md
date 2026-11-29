# Match report constraints

The AUTO report's per-goal clips must agree with the report they came from.
This domain holds that agreement as named predicates. The machine view is
`data/match_report_constraints.json`, and the prose page
`data/match_report_constraints.md` mirrors the wiki page of the same name.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-MATCH-01", "text": "…", "tiers": ["A", "B"], "scope": "clips",
    "owner": "match-report"}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$`, the family token is `MATCH`, and it is unique.
- `tiers` is a subset of `A`, `B` — the runtime oracle and the seeded fuzz. The
  issue names no Alloy model, so the domain carries no tier C. Empty `tiers`
  requires `deferred.unblocked_by`.
- `owner` is `match-report`. The domain owns no citation: the report builder
  owns the goal rules and this domain only checks that the clips agree.

The domain has three predicates: one clip per goal event, in minute order
(`C-MATCH-01`); a clip count equal to the saved score's goals (`C-MATCH-02`);
and a running score on the last clip equal to the saved score (`C-MATCH-03`).

## Checker

```bash
python tools/check_match_report_constraints.py --check --print-summary
python tools/check_match_report_constraints.py --plants --print-summary
python tools/check_match_report_constraints.py --oracle scripts/sim/league/match_report_constraints.gd
python tools/check_match_report_constraints.py --self-test
```

`--check` fails when an ID is on one side and not the other, an ID repeats, an
entry has neither tiers nor a deferral, a tier is not A or B, the family token
is wrong, `owner` is not `match-report`, or an entry carries a citation.
`--oracle` reads the oracle's `DEFERRED` table and fails closed when it
disagrees with the registry.

CI runs `--self-test`, `--check`, `--plants` and `--oracle` as
`match-report-constraints-lint` (tier 1, ≤5 s). `tests/test_match_report_fuzz.gd`
is the Tier B corpus and runs on tier 2 only.

## Plants

`data/match_report_plants.json` is the corpus of known-defect plants: a stable
`name`, its expected `C-*` ids, a `scope` and `sql`. A plant flagged `miss` is
the must-miss control: its SQL touches no checked column, so it must never
report its id. `--plants` fails on a plant id missing from the registry, an
unknown scope, or a corpus with no control plant.

## Dispatch

The oracle exposes `MatchReportConstraints.after_clips(fixture_id)`, inert
unless `audit_enabled` is set, and `LeagueHighlights.store_auto` calls it after
the clips are stored. It reads the committed fixture, its events and its clips,
so a fixture whose clip list and scoreline disagree is recorded by id.

## Wiki

The wiki page `Match report constraints` is the prose source of truth;
`data/match_report_constraints.md` is its mirror so the tier-1 gate can compare
them offline.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids it.
The registry is the machine view.
