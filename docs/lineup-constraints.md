# Lineup constraints

The lineup's invariants live in one machine-readable registry,
`data/lineup_constraints.json`, and one prose page mirroring the wiki:
`data/lineup_constraints.md`. Both move together.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-LINEUP-01", "text": "…", "tiers": ["A", "B", "C"], "scope": "xi",
    "owner": "lineup", "cites": ["C-ELIG-01", "C-ELIG-07", "C-ELIG-08"]}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$`, the family token is `LINEUP`, and it is unique.
- `tiers` is a subset of `A`, `B`, `C` — the runtime oracle, the seeded fuzz and
  the Alloy model. Empty `tiers` requires `deferred.unblocked_by`.
- `owner` is `lineup`; `cites` names the market eligibility and availability
  facts this domain reads but does not own. A self-citation is a failure.
  Citations resolve against `data/constraint_ownership.json` (#676); an absent
  owner registry is `pending` until it lands.

The domain has thirteen predicates (see the table): the eligibility, availability,
keeper and saved-XI facts, the seven-body floor, the catalogue and matchday
pick — shirt score and fill order (`C-LINEUP-06`), one man per shirt
(`C-LINEUP-07`), a catalogue shape (`C-LINEUP-08`), the preferred survives the
bar (`C-LINEUP-09`), a pure pick (`C-LINEUP-10`), one shape everywhere
(`C-LINEUP-11`) — Turkey's, Greece's and Czechia's matchday caps
(`C-LINEUP-12`, `-13`).

## Tiers

Tier A is the runtime oracle below. Tier B is the seeded fuzz tail of
`tests/test_lineup_constraints.gd`, a
seeded corpus that proves the pick never fields an ineligible or unavailable
player, holds one keeper, compares the saved XI with the picked one
(`C-LINEUP-04`), and reads the floor; CI tier 2 only. Tier C is the Alloy model.

The pick composes through `LineupSelection` (`lineup_selection.gd`) with the
same stubbornness bar; `C-LINEUP-09`'s 50% bottom rate and whole-family-out case
stay deferred, unfiled ([`deferred.md`](deferred.md) rank 5).

## Checker

```bash
python tools/constraints/check.py --domain lineup --check --print-summary
python tools/constraints/check.py --domain lineup --plants --print-summary
python tools/constraints/check.py --domain lineup --alloy tools/formal/lineup/model.als
python tools/constraints/check.py --domain lineup --oracle scripts/sim/league/lineup_constraints.gd
python tools/constraints/check.py --domain lineup --self-test
```

`--check` fails when an ID is on one side and not the other, an ID repeats, an
entry has neither tiers nor a deferral, a tier is not A/B/C, the family token is
wrong, `owner` is not `lineup`, or a citation is malformed or self-referential.
`--alloy` requires every tier-C ID the model declares to exist in the registry
and every tier-C predicate to be declared. `--oracle` reads the oracle's
`DEFERRED` table and fails closed when it disagrees with the registry.

CI runs `--self-test`, `--check`, `--plants`, `--oracle` and `--alloy` as
`lineup-constraints-lint` (tier 1, ≤5 s).

## Plants

`data/lineup_plants.json` is the corpus of known-defect plants: a stable `name`,
its expected `C-*` id, a `scope`, `sql` bound to the club, and typed
`overrides`. A plant flagged `miss` is the must-miss control: its SQL touches no
checked column, so it must never report its id. `--plants` fails on a plant id
missing from the registry, an unknown scope, a missing Alloy broken file, an
orphan variant, or a corpus with no control plant.

## Tier C Alloy

`tools/formal/lineup/model.als` declares every tier-C ID and checks it at a
finite scope. Each file under `broken/` removes one fact; CI requires a
counterexample or the job fails. `tools/formal/alloy_check.py --broken-from
data/lineup_plants.json` runs both proofs against a pinned jar on tier 2.

## Wiki

The wiki page `Lineup constraints` is the prose source of truth;
`data/lineup_constraints.md` is its mirror so the tier-1 gate can compare them
offline.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
The registry is the machine view.
