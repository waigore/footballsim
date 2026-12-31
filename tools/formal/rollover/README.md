# Rollover Alloy model

The Tier C proof for the rollover constraint registry. The model lives here and
runs on CI tier 2 only.

## Scope

| Predicate | Signature or assert |
|-----------|---------------------|
| C-ROLL-01 | `bump`, `C_ROLL_01` |
| C-ROLL-02 | `trace_complete`, `trace_unique`, `trace_ordered`, `C_ROLL_02` |
| C-ROLL-04 | `detail_switch_law`, `C_ROLL_04` |

`Step` is ordered by `util/ordering`. `Run.trace` maps every step to a position;
the facts require a complete, unique, ordered mapping. `Seed` / `Bump` model the
index and label moving together. `Comp` models a queued `detail_switch` apply:
pending replaces detail, pending clears, and at least one Full league survives.

## Broken variants

| Variant | Predicate |
|---------|-----------|
| `broken/bump_skips_one.als` | C-ROLL-01 |
| `broken/step_skipped.als` | C-ROLL-02 |
| `broken/step_order.als` | C-ROLL-02 |
| `broken/step_repeated.als` | C-ROLL-02 |
| `broken/detail_switch_loses_full.als` | C-ROLL-04 |

## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/rollover/model.als \
  --broken-from data/rollover_plants.json
```

Drift gate:
`python tools/constraints/check.py --domain rollover --check --alloy tools/formal/rollover/model.als`.
