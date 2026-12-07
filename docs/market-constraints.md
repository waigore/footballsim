# Market constraints

The market's named invariants live in one machine-readable registry,
`data/market_constraints.json`, and one prose page that mirrors the wiki:
`data/market_constraints.md`. Both move in the same change.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-MONEY-01", "text": "…", "tiers": ["A", "B", "C"], "scope": "ledger"},
   {"id": "C-PRIZE-01", "text": "…", "tiers": ["A", "B", "C"], "scope": "prize"}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$` and is unique.
- `tiers` is a subset of `A`, `B`, `C` — the runtime oracle, the seeded fuzz and
  the Alloy model. Empty `tiers` requires `deferred.unblocked_by`.
- Deferred predicates stay listed until their rule lands; the oracle's
  `DEFERRED` table may name only them. The registry currently has none.

## Checker

```bash
python tools/constraints/check_market_constraints.py --check --print-summary
python tools/constraints/check_market_constraints.py --plants
python tools/constraints/check_market_constraints.py --alloy tools/formal/market/model.als
python tools/constraints/check_market_constraints.py --oracle scripts/sim/market/market_constraints.gd
python tools/constraints/check_market_constraints.py --self-test
```

`--check` fails when an ID is on one side and not the other, an ID repeats, an
entry has neither tiers nor a deferral, or a tier is not A/B/C. `--alloy`
requires every `C-*` ID the model declares to exist in the registry, and every
tier-C predicate to be declared; no model file prints `no model` and exits 0.
`--oracle` reads the oracle's `DEFERRED` table and fails closed when the file or
the table is missing, or when a name disagrees with the registry.

## Plants

`data/market_plants.json` is the one corpus of known-defect plants shared by
the oracle sandbox, the fuzz verb, the constraint tests and the Alloy gate.
Each plant carries a stable `name`, its expected `C-*` id, a `scope`, `sql`
where `?` binds the deal, and optional typed `overrides`. A plant flagged
`miss` is the must-miss control: its SQL touches no checked column, so it must
never report its id, which proves the other plants do not catch by accident.
`--plant` runs the clean scan first; a save that already reports the expected
id fails with `dirty_save` instead of counting the plant caught. Alloy linkage
is map-only: `alloy.broken` names a `tools/formal/market/broken/<stem>.als`,
and `tools/constraints/check_alloy.py --broken-from data/market_plants.json` expands the
list, so no workflow keeps a second variant list. `--check` and `--plants` fail
on a plant id missing from the registry, an unknown scope, a missing broken
file, an orphan variant, a corpus with no control plant, or a consumer that
keeps its own plant table.

CI runs it as `market-constraints-lint` (tier 1, ≤5 s).

## Tier C Alloy

`tools/formal/market/model.als` declares every tier-C ID and checks it at a
finite scope. Each file under `broken/` removes one fact; CI requires a
counterexample or the job fails. `tools/constraints/check_alloy.py` runs both proofs against
a pinned jar on tier 2.

## Wiki

The wiki page `Market constraints` is the prose source of truth; `data/market_constraints.md`
is its mirror so the tier-1 gate can compare them offline. The design decision is
[DR-20261129-02](https://github.com/waigore/footballsim/wiki/dr-20261129-02).

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
The registry is the machine view.
