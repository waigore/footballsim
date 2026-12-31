# Development Alloy model

The Tier C proof for the development constraint registry. The model lives here,
at `tools/formal/development/`, and runs on CI tier 2 only.

## Scope

`model.als` declares these predicates and checks them at a finite scope:

| Predicate | Signature or assert |
|-----------|---------------------|
| C-DEV-01 | `c_dev_01`, `C_DEV_01` (directed `Tick` graph: same state, seed and month map to one state, and a repeated month key is a no-op) |
| C-DEV-02 | `c_dev_02`, `C_DEV_02` (sub-stats in 1..99, outfield gloves frozen, upward moves stay under the stored ceiling) |
| C-DEV-04 | `c_dev_04`, `C_DEV_04` (keeper and outfield peak bands, club grades 1..5, every sub-stat in exactly one family) |
| C-DEV-05 | `c_dev_05`, `C_DEV_05` (academy roster disjoint from the XI, senior squad, registration, contract and shortlist) |
| C-DEV-06 | `c_dev_06`, `C_DEV_06` (academy-to-senior step, contract and registration written, at most one promotion per player) |
| C-DEV-07 | `c_dev_07`, `C_DEV_07` (intake is academy with homegrown provenance and `potential >= ovr`; promotion keeps the provenance) |

Signatures: `State`, `Month`, `Tick`, `Club`, `Player`, `SubKey`, `Family`,
`Change`, `Registration`, `Contract`, `Shortlist`, `Promotion` and `Intake`,
plus the `Role`, `Roster` and `Squad` enums and a `Bool`.

C-DEV-03, C-DEV-08 and C-DEV-09 are numeric identities over `FCRatings.card`.
They stay on Tiers A + B and are deliberately absent from this model. C-DEV-08's
Alloy unblocker is an `ArchetypeExample` signature if the archetype generator is
modelled later; C-DEV-09 follows the same numeric identity path.

The Alloy scope is finite, so `SubKey` stands for the 34 sub-stats
structurally: the modelled fact is that every key has exactly one family, not a
literal count of thirty-four atoms. The five fixed `Family` singletons carry
the five-family partition.

Every explicit check carries the bounds it needs; raise a bound only when a
predicate needs it, and record the reason here.

## Broken variants

Each variant removes one fact. CI requires a counterexample; a variant with no
counterexample fails the job.

| Variant | Predicate |
|---------|-----------|
| `broken/non_idempotent_tick.als` | C-DEV-01 |
| `broken/sub_over_ceiling.als` | C-DEV-02 |
| `broken/two_families.als` | C-DEV-04 |
| `broken/academy_in_xi.als` | C-DEV-05 |
| `broken/double_promotion.als` | C-DEV-06 |
| `broken/intake_wrong_home.als` | C-DEV-07 |

## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/development/model.als \
  --broken-from data/development_plants.json
```

The drift gate is
`python tools/constraints/check.py --domain development --check --alloy tools/formal/development/model.als`.
It fails when a tier-C registry ID is missing from the model, when the model
declares an ID the registry does not hold, or when a model assert carries no ID.
`tools/constraints/run_constraints_lint.py` picks the model up automatically once
`model.als` exists.
