# Season geometry Alloy model

The Tier C proof for the season-geometry constraint registry. The model lives
here, at `tools/formal/season_geometry/`, and runs on CI tier 2 only.

## Scope

`model.als` declares these predicates and checks them at a finite scope:

| Predicate | Signature or assert |
|-----------|---------------------|
| C-GEOM-01 | `ge01`, `C_GEOM_01` |
| C-GEOM-02 | `ge02`, `C_GEOM_02` |
| C-GEOM-03 | `ge03`, `C_GEOM_03` |
| C-GEOM-04 | `ge04`, `C_GEOM_04` |
| C-GEOM-05 | `ge05`, `C_GEOM_05` |
| C-GEOM-09 | `ge09`, `C_GEOM_09` (a `SpainLink extends Link` carries the Spanish cascade's equal-size pair) |
| C-GEOM-12 | `ge12`, `C_GEOM_12` (a `SplitLeague extends League` carries locked bands; Alloy still models Scotland's halves, runtime covers Czechia 6/4/6) |

Signatures: `League` (active bit, declared and actual member sets), `Cup`
(entrants and a club-to-round relation), `Continental`, `Club` (league and
European memberships), `Round`, `Link` (a pyramid pair with its promotes and
relegates sets), `SpainLink` (a `Link` for the Spanish cascade; it inherits
`Link`, so the C-GEOM-04 fact already covers it and `ge09` restates the
equal-size pair for C-GEOM-09) and `SplitLeague` (a `League` with its locked top
and bottom halves for C-GEOM-12). Raise a bound only when a predicate needs it,
and record the reason here.

## Broken variants

Each variant removes one fact. CI requires a counterexample; a variant with no
counterexample fails the job.

| Variant | Predicate |
|---------|-----------|
| `broken/membership_count.als` | C-GEOM-01 |
| `broken/double_european_entry.als` | C-GEOM-02 |
| `broken/two_league_membership.als` | C-GEOM-03 |
| `broken/unbalanced_pyramid.als` | C-GEOM-04 |
| `broken/cup_double_entry.als` | C-GEOM-05 |
| `broken/split_cross_half.als` | C-GEOM-12 |

## Tier B

`tests/test_season_geometry_constraints.gd` carries the seeded corpus behind the
Tier B claim for C-GEOM-01 and C-GEOM-03 as its fuzz tail: it draws balanced
membership swaps from a
fixed seed and asserts the membership count and the known-tier membership hold,
then proves an unbalanced move is caught. It runs on CI tier 2, never the merge
gate.

## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/season_geometry/model.als \
  --broken-from data/season_geometry_plants.json
```

The drift gate is
`python tools/constraints/check.py --domain season_geometry --check --alloy tools/formal/season_geometry/model.als`.
It fails when a tier-C registry ID is missing from the model, when the model
declares an ID the registry does not hold, or when a model assert carries no ID.
