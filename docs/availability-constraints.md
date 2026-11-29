# Availability constraints

The availability domain's named invariants live in one machine-readable
registry, `data/availability_constraints.json`, and one prose page that mirrors
the wiki: `data/availability_constraints.md`. Both move in the same change.

## Shape

```json
{"version": 1,
 "predicates": [
   {"id": "C-AVAIL-01", "text": "…", "tiers": ["A", "B", "C"], "scope": "ban",
    "owner": "availability"}
 ]}
```

- `id` matches `^C-[A-Z]+-\d{2}$`, the family token is `AVAIL`, and it is unique.
- `tiers` is a subset of `A`, `B`, `C` — the runtime oracle, the seeded fuzz and
  the Alloy model. Empty `tiers` requires `deferred.unblocked_by`.
- `owner` is `availability`; `cites` names a fact another domain owns. A
  self-citation is a failure. Cross-domain resolution lands with the ownership
  map (#676); until then the checker validates citation shape only.

The domain has seven predicates: a suspension is competition-scoped
(`C-AVAIL-01`), an injury is body-wide (`C-AVAIL-02`), the OUT list is the rows
that apply (`C-AVAIL-03`), AUTO and WATCH settle the same event set
(`C-AVAIL-04`), the boundary keeps bans while clearing injuries and discipline
(`C-AVAIL-05`, citing `C-ROLL-02` for the order), only a domestic league
thresholds on yellows (`C-AVAIL-06`), and each league clamps the house cut-offs
to its own length (`C-AVAIL-07`).

## Tiers

Tier A is the runtime oracle plus the AUTO/WATCH parity test. Tier B is
`tests/test_availability_fuzz.gd`, a seeded corpus of injury and ban masks that
proves scoping, the body-wide injury and OUT parity, and that every shipped
league clamps its cut-offs to its own length; it runs on CI tier 2, never the
merge gate. Tier C is the Alloy model at `tools/formal/availability/`.

## Checker

```bash
python tools/check_availability_constraints.py --check --print-summary
python tools/check_availability_constraints.py --plants --print-summary
python tools/check_availability_constraints.py --alloy tools/formal/availability/model.als
python tools/check_availability_constraints.py --oracle scripts/sim/league/availability_constraints.gd
python tools/check_availability_constraints.py --self-test
```

`--check` fails when an ID is on one side and not the other, an ID repeats, an
entry has neither tiers nor a deferral, a tier is not A/B/C, the family token is
wrong, `owner` is not `availability`, or a citation is malformed or
self-referential. `--alloy` requires every tier-C ID the model declares to exist
in the registry and every tier-C predicate to be declared. `--oracle` reads the
oracle's `DEFERRED` table and fails closed when it disagrees with the registry.

CI runs `--self-test`, `--check`, `--plants`, `--oracle` and `--alloy` as
`availability-constraints-lint` (tier 1, ≤5 s).

## Plants

`data/availability_plants.json` is the corpus of known-defect plants: a stable
`name`, its expected `C-*` id, a `scope`, `sql` bound to the club, and typed
`overrides`. A plant flagged `miss` is the must-miss control: its SQL touches no
checked value, so it must never report its id. `--plants` fails on a plant id
missing from the registry, an unknown scope, a missing Alloy broken file, an
orphan variant, or a corpus with no control plant.

## Tier C Alloy

`tools/formal/availability/model.als` declares every tier-C ID and checks it at
a finite scope. Each file under `broken/` removes one fact; CI requires a
counterexample or the job fails. `tools/check_alloy.py --broken-from
data/availability_plants.json` runs both proofs against a pinned jar on tier 2.

## Deferred

Yellow cut-off and last-matchday predicates stay on
[#660](https://github.com/waigore/footballsim/issues/660) until the house table
lands; ranked in [`deferred.md`](deferred.md).

## Wiki

The wiki page `Availability constraints` is the prose source of truth;
`data/availability_constraints.md` is its mirror so the tier-1 gate can compare
them offline.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
The registry is the machine view.
