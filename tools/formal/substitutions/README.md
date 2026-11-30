# Substitutions Alloy model

The Tier C proof for the substitutions constraint registry. The model lives here
and runs on CI tier 2 only.

## Scope

| Predicate | Signature or assert |
|-----------|---------------------|
| C-SUB-01 | `sub01`, `C_SUB_01` |
| C-SUB-02 | `sub02`, `C_SUB_02` |
| C-SUB-03 | `sub03`, `C_SUB_03` |
| C-SUB-04 | `C_SUB_04` |
| C-SUB-05 | `sub05`, `C_SUB_05` |

`Team` carries the named-bench, change and window counters, plus the
extra-time grant. `Bool` distinguishes extra time from its grant.

## Broken variants

| Variant | Predicate |
|---------|-----------|
| `broken/bench_over_cap.als` | C-SUB-01 |
| `broken/sixth_change.als` | C-SUB-02 |
| `broken/extra_window.als` | C-SUB-03 |
| `broken/et_grant_too_big.als` | C-SUB-05 |

## Run

```bash
python tools/check_alloy.py --jar /path/to/alloy.jar \
  --model tools/formal/substitutions/model.als \
  --broken-from data/substitutions_plants.json
```

Drift gate:
`python tools/check_substitutions_constraints.py --check --alloy tools/formal/substitutions/model.als`.
