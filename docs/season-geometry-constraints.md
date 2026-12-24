# Season geometry constraints

The season's membership and access invariants live in a registry,
`data/season_geometry_constraints.json`, mirroring the wiki prose page
`data/season_geometry_constraints.md`. Both change together.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-GEOM-01", "text": "…", "tiers": ["A", "B", "C"], "scope": "league",
    "owner": "season-geometry"}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$`, the family token is `GEOM`, and it is unique.
- `tiers` is a subset of `A`, `B`, `C` — the runtime oracle, the seeded fuzz and
  the Alloy model. Empty `tiers` requires `deferred.unblocked_by`.
- `owner` is `season-geometry`; `cites` names a fact another domain owns. A
  self-citation is a failure. Citations resolve against
  `data/constraint_ownership.json` (#676); an absent owner registry is
  `pending` until it lands.

The domain has twenty-seven predicates: league membership counts (`C-GEOM-01`),
one live European entry bar the drop-down (`C-GEOM-02`), a kept deepest-tier
membership (`C-GEOM-03`), an equal-size promotion and relegation swap
(`C-GEOM-04`), cup pool integrity (`C-GEOM-05`), cup hosting order
(`C-GEOM-06`), the Dutch period pool (`C-GEOM-07`), European access
(`C-GEOM-08`), the Spanish cascade's equal-size pairs (`C-GEOM-09`), filial
cohabitation / auto-drop (`C-GEOM-10`), the projection's zero-mutation match
(`C-GEOM-11`), the split league's locked bands (`C-GEOM-12`), the Turkish,
Norwegian and Polish ladders (`C-GEOM-13`–`15`), the closed league with finals
(`C-GEOM-16`), the Australia Cup pool (`C-GEOM-17`), the Finals Series bracket
(`C-GEOM-18`), the J2 play-off (`C-GEOM-19`), the Japanese cup pools
(`C-GEOM-20`), the A-League's Asian places (`C-GEOM-21`), the K League play-off
(`C-GEOM-22`), the Korea Cup pool (`C-GEOM-23`), the pyramid link registry
(`C-GEOM-24`), rule-driven splits (`C-GEOM-25`), sourced cups (`C-GEOM-26`) and Danish
cup rounds (`C-GEOM-27`).

## Checker

```bash
python tools/constraints/check.py --domain season_geometry --check --print-summary
python tools/constraints/check.py --domain season_geometry --plants --print-summary
python tools/constraints/check.py --domain season_geometry --alloy tools/formal/season_geometry/model.als
python tools/constraints/check.py --domain season_geometry --oracle scripts/sim/league/geometry_constraints.gd
python tools/constraints/check.py --domain season_geometry --self-test
```

`--check` fails when an ID is on one side and not the other, an ID repeats, an
entry has neither tiers nor a deferral, a tier is not A/B/C, the family token is
wrong, `owner` is not `season-geometry`, or a citation is malformed or
self-referential. `--alloy` requires every tier-C ID the model declares to exist
in the registry and every tier-C predicate to be declared. `--oracle` reads the
oracle's `DEFERRED` table and fails closed when it disagrees with the registry.

CI runs all five as `season-geometry-constraints-lint` (tier 1, ≤5 s).

## Plants

`data/season_geometry_plants.json` is the corpus of known-defect plants: a
stable `name`, its expected `C-*` id, a `scope`, `sql`, and typed `overrides`. A
plant flagged `miss` is the must-miss control: its SQL touches no checked
column, so it must never report its id. `--plants` fails on a plant id missing
from the registry, an unknown scope, a missing Alloy broken file, an orphan
variant, or a corpus with no control plant.

## Tier C Alloy

`tools/formal/season_geometry/model.als` declares every tier-C ID and checks it
at a finite scope. Each file under `broken/` removes one fact; CI requires a
counterexample or the job fails. `tools/formal/alloy_check.py --broken-from
data/season_geometry_plants.json` runs both proofs against a pinned jar on
tier 2.

## Dispatch

The oracle exposes `SeasonGeometryConstraints.after_geometry()`, inert unless
`audit_enabled` is set. Settle and rollover call `ConstraintOracles.after` from
the ownership seam (#676); the geometry check is registered there.

## Wiki

The wiki page `Season geometry constraints` is the prose source of truth;
`data/season_geometry_constraints.md` is its mirror so the tier-1 gate can
compare them offline.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
The registry is the machine view.
