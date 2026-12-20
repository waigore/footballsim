# Lineup Alloy model

The Tier C proof for the lineup constraint registry. The model lives here, at
`tools/formal/lineup/`, and runs on CI tier 2 only.

## Scope

`model.als` declares these predicates and checks them at a finite scope:

| Predicate | Signature or assert |
|-----------|--------------------|
| C-LINEUP-01 | `lineup01`, `C_LINEUP_01` |
| C-LINEUP-02 | `lineup02`, `C_LINEUP_02` |
| C-LINEUP-03 | `lineup03`, `C_LINEUP_03` |
| C-LINEUP-04 | `lineup04`, `C_LINEUP_04` |
| C-LINEUP-05 | `lineup05`, `C_LINEUP_05` |
| C-LINEUP-08 | `lineup08`, `C_LINEUP_08` |
| C-LINEUP-06 | `lineup06`, `C_LINEUP_06` |
| C-LINEUP-07 | `lineup07`, `C_LINEUP_07` |
| C-LINEUP-09 | `lineup09`, `C_LINEUP_09` |
| C-LINEUP-10 | `lineup10`, `C_LINEUP_10` |
| C-LINEUP-11 | `lineup11`, `C_LINEUP_11` |

Signatures: `Player` (eligible / available / keeper bits plus the `def`, `phy`,
`ovr` and `number` the stand-in order reads), `Bool`, `Lineup` (saved and
fielded sets, the `glove` slot, the `kicked_off` bit and per-player shirt
assignment for the short-XI contiguous 1..N rule, and the fielded and preferred
catalogue bits), and `Seat` (the shirt a mid-match shape change hands to one
active player, so `C_LINEUP_07` models injective player-to-slot seating —
distinct seats per active, keeper in slot 1, contiguous 1..N — not just the
filled count).
The model runs at `6 Player, 2 Lineup, 4 Seat`, except `C_LINEUP_02`, which needs
`14 Player` so eleven fit players and an unavailable one can coexist. Raise a bound only when a predicate needs it, and record the
reason here.

## Broken variants

Each variant removes one fact. CI requires a counterexample; a variant with no
counterexample fails the job.

| Variant | Predicate |
|---------|-----------|
| `broken/ineligible_fielded.als` | C-LINEUP-01 |
| `broken/unavailable_fielded.als` | C-LINEUP-02 |
| `broken/two_keepers.als` | C-LINEUP-03 |
| `broken/keeperless.als` | C-LINEUP-03 |
| `broken/short_kickoff.als` | C-LINEUP-05 |
| `broken/off_catalogue_shape.als` | C-LINEUP-08 |
| `broken/overfilled_shirts.als` | C-LINEUP-06 |
| `broken/shared_shirt.als` | C-LINEUP-07 |
| `broken/forced_switch.als` | C-LINEUP-09 |
| `broken/impure_pick.als` | C-LINEUP-10 |

## Tier B

`tests/test_lineup_constraints.gd` carries the seeded corpus behind the Tier B
claim for C-LINEUP-01…05 as its fuzz tail: it draws eligibility and availability
masks from a fixed seed,
asserts the pick never fields an ineligible or unavailable player and holds
exactly one keeper when one is fit, nominates the highest-`def` fit outfielder
in the keeper slot when none is, compares the saved XI with the XI the pick
and the pre-match briefing field, and reads the seven-body floor. It runs on CI
tier 2, never the merge gate.

## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/lineup/model.als \
  --broken-from data/lineup_plants.json
```

The drift gate is
`python tools/constraints/check.py --domain lineup --check --alloy tools/formal/lineup/model.als`.
It fails when a tier-C registry ID is missing from the model, when the model
declares an ID the registry does not hold, or when a model assert carries no ID.
