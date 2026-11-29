# Availability Alloy model

The Tier C proof for the availability constraint registry. The model lives here,
at `tools/formal/availability/`, and runs on CI tier 2 only.

## Scope

`model.als` declares these predicates and checks them at a finite scope:

| Predicate | Signature or assert |
|-----------|---------------------|
| C-AVAIL-01 | `avail01`, `C_AVAIL_01` |
| C-AVAIL-02 | `avail02`, `C_AVAIL_02` |
| C-AVAIL-05 | `avail05`, `C_AVAIL_05` |

Signatures: `Absence` (kind, one-competition-or-none, pending), `Briefing`
(competition and listed rows), `Settle` (auto and watch row sets), `Boundary`
(before, after and remaining discipline), `Discipline` and `Competition`. The
model runs at `5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary,
2 Discipline`.

`C-AVAIL-03` (OUT parity) and `C-AVAIL-04` (settle parity) are proven at Tier A
and Tier B: the first by the oracle and the seeded corpus, the second by the
AUTO/WATCH parity test.

## Broken variants

Each variant removes one fact. CI requires a counterexample; a variant with no
counterexample fails the job.

| Variant | Predicate |
|---------|-----------|
| `broken/ban_leaks.als` | C-AVAIL-01 |
| `broken/injury_scoped.als` | C-AVAIL-02 |
| `broken/boundary_injury_survives.als` | C-AVAIL-05 |

## Tier B

`tests/test_availability_fuzz.gd` is the seeded corpus behind the Tier B claim
for C-AVAIL-01…03: it draws injury and ban masks from a fixed seed and asserts
a ban stays in its competition, an injury applies in every competition, and the
OUT list is the rows that apply.

## Run

```bash
python tools/check_alloy.py --jar /path/to/alloy.jar \
  --model tools/formal/availability/model.als \
  --broken-from data/availability_plants.json
```

The drift gate is
`python tools/check_availability_constraints.py --check --alloy
tools/formal/availability/model.als`. It fails when a tier-C registry ID is
missing from the model, when the model declares an ID the registry does not
hold, or when a model assert carries no ID.
