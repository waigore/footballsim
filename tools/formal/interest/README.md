# Interest Alloy model

The Tier C proof for the interest constraint registry. The model lives here and
runs on CI tier 2 only.

## Scope

| Predicate | Signature or assert |
|-----------|---------------------|
| C-INT-02 | `int02`, `C_INT_02` |

`Shortlist.followed` is one set of clubs, so the model has a single shortlist
across every competition. `C-INT-02` keeps every unplayed fixture that touches a
followed club on Watch.

## Broken variants

| Variant | Predicate |
|---------|-----------|
| `broken/followed_on_auto.als` | C-INT-02 |

## Run

```bash
python tools/constraints/check_alloy.py --jar /path/to/alloy.jar \
  --model tools/formal/interest/model.als \
  --broken-from data/interest_plants.json
```

Drift gate:
`python tools/constraints/check_interest_constraints.py --check --alloy tools/formal/interest/model.als`.
