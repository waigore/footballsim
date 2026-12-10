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
  self-citation is a failure. Citations resolve against
  `data/constraint_ownership.json` (#676); a missing owner is `pending`.

The domain holds fourteen predicates: competition-scoped bans (`C-AVAIL-01`),
body-wide injuries (`C-AVAIL-02`), the OUT list as the applicable rows
(`C-AVAIL-03`), AUTO/WATCH settle parity (`C-AVAIL-04`), the boundary
(`C-AVAIL-05`, citing `C-ROLL-02`), league-only yellow thresholds clamped to
their own length (`C-AVAIL-06`, `C-AVAIL-07`), re-scoped or lapsed bans that
keep their booked count (`C-AVAIL-08`, `C-AVAIL-09`), print parity
(`C-AVAIL-10`), association-crossing reds and second yellows (`C-AVAIL-11`),
healing by elapsed days × rate (`C-AVAIL-12`), the live return date
(`C-AVAIL-13`), and one stored injury row per player per fixture, drawn inside
its grade from the fixture seed (`C-AVAIL-14`).

## Tiers

Tier A is the runtime oracle plus the AUTO/WATCH parity test. Tier B is
`tests/test_availability_constraints.gd`, a seeded corpus of injury and ban masks; it
proves scoping, OUT parity, cut-off length and the re-scope count on CI tier 2,
never the merge gate. Tier C is the Alloy model at `tools/formal/availability/`.

## Checker

```bash
python tools/constraints/check.py --domain availability --check --print-summary
python tools/constraints/check.py --domain availability --plants --print-summary
python tools/constraints/check.py --domain availability --alloy tools/formal/availability/model.als
python tools/constraints/check.py --domain availability --oracle scripts/sim/league/availability_constraints.gd
python tools/constraints/check.py --domain availability --self-test
```

`--check` fails on a mismatched or duplicate ID, an entry with neither tiers nor
a deferral, a bad tier, family token or `owner`, or a malformed/self citation.
`--alloy` requires every tier-C ID the model declares to exist in the registry
and vice versa. `--oracle` reads the `DEFERRED` table and fails closed on drift.

CI runs all five modes as `availability-constraints-lint` (tier 1, ≤5 s).

## Plants

`data/availability_plants.json` is the corpus of known-defect plants: a stable
`name`, expected `C-*` id, `scope`, `sql` bound to the club, and typed
`overrides`. A `miss` plant is the must-miss control: its SQL touches no checked
value, so it must never report its id. `--plants` fails on a missing registry id,
unknown scope, missing Alloy broken file, orphan variant, or no control plant.

## Tier C Alloy

`tools/formal/availability/model.als` declares every tier-C ID and checks it at
a finite scope. Each file under `broken/` removes one fact; CI requires a
counterexample or the job fails. `tools/formal/alloy_check.py --broken-from
data/availability_plants.json` runs both proofs against a pinned jar on tier 2.

## Deferred and out of scope

- **Deferred:** none; every predicate carries a tier. See [`deferred.md`](deferred.md).
- **Out of scope:** concussion subs, extra injury stoppage (Substitutions page).

## Wiki

The wiki page `Availability constraints` is the prose source of truth;
`data/availability_constraints.md` mirrors it for the offline tier-1 gate.

Do not carry predicate IDs in `.gd` comments; `no-comments-lint` forbids them.
