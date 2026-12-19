# Interest Alloy model

The Tier C proof for the interest constraint registry. The model lives here and
runs on CI tier 2 only.

## Scope

| Predicate | Signature or assert |
|-----------|---------------------|
| C-INT-02 | `int02`, `C_INT_02` |

`Shortlist.followed` is one set of clubs, so the model has a single shortlist
across every competition. `C-INT-02` keeps a followed tie on Watch by default,
while an explicit fixture choice (`Watch` or `Auto`) always wins and two
followed sides resolve watch-wins. The `sanity` run requires a played followed
tie on Auto with no explicit choice, which sanctions the ADVANCE TO DATE
force-Auto carve-out; the rule only constrains unplayed ties.

## Broken variants

| Variant | Predicate |
|---------|-----------|
| `broken/followed_on_auto.als` | C-INT-02 |

## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/interest/model.als \
  --broken-from data/interest_plants.json
```

Drift gate:
`python tools/constraints/check.py --domain interest --check --alloy tools/formal/interest/model.als`.
