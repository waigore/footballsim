# Fixtures Alloy model

The Tier C proof for the fixtures constraint registry. The model lives here and
runs on CI tier 2 only.

## Scope

| Predicate | Signature or assert |
|-----------|---------------------|
| C-FIX-01 | `fix01`, `C_FIX_01` |
| C-FIX-02 | `fix02`, `C_FIX_02` |

`Fixture` carries a competition, two clubs, a matchday and a date. `C-FIX-01`
keeps the key unique; `C-FIX-02` keeps a club off two fixtures on one date.

## Broken variants

| Variant | Predicate |
|---------|-----------|
| `broken/duplicate_key.als` | C-FIX-01 |
| `broken/same_date_clash.als` | C-FIX-02 |

## Run

```bash
python tools/constraints/check_alloy.py --jar /path/to/alloy.jar \
  --model tools/formal/fixtures/model.als \
  --broken-from data/fixtures_plants.json
```

Drift gate:
`python tools/constraints/check_fixtures_constraints.py --check --alloy tools/formal/fixtures/model.als`.
