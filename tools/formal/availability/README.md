# Availability Alloy model

The Tier C proof for the availability constraint registry. The model lives here,
at `tools/formal/availability/`, and runs on CI tier 2 only.

## Scope

`model.als` declares these predicates and checks them at a finite scope:

| Predicate | Signature or assert |
|-----------|---------------------|
| C-AVAIL-01 | `avail01`, `C_AVAIL_01` |
| C-AVAIL-02 | `avail02`, `C_AVAIL_02` |
| C-AVAIL-05 | `avail05`, `C_AVAIL_05` |
| C-AVAIL-06 | `avail06`, `C_AVAIL_06` |
| C-AVAIL-07 | `avail07`, `C_AVAIL_07` |
| C-AVAIL-09 | `pendingCount`, `C_AVAIL_09` (ban serving and forfeit/void decree) |
| C-AVAIL-10 | `printServed`, `C_AVAIL_10` (printed ban and fielded body) |
| C-AVAIL-12 | `heal12`, `C_AVAIL_12` |
| C-AVAIL-13 | `heal13`, `C_AVAIL_13` |
| C-AVAIL-14 | `avail14`, `C_AVAIL_14` |


Signatures: `Absence` (kind, one-competition-or-none, pending), `Briefing`
(competition and listed rows), `Settle` (auto and watch row sets), `Boundary`
(before, after and remaining discipline), `Heal` (rows before and after a tick,
the stale rows it must drop, and the rows whose return date it reached),
`Discipline` and `Competition`, plus `League` (a competition carrying its last
scheduled matchday and the clamped five-, ten- and fifteen-card cut-offs),
`Fielding` (eligible and available body bits) and `Forfeit` (pending-ban
counts before and after a fixture with its friendly flag). The model runs at
`5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal,
2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding,
2 Forfeit, 8 Int`.

`C-AVAIL-03` (OUT parity) and `C-AVAIL-04` (settle parity) are proven at Tier A
and Tier B: the first by the oracle and the seeded corpus, the second by the
AUTO/WATCH parity test.

## Broken variants

Each variant removes one fact. CI requires a counterexample; a variant with no
counterexample fails the job.

| Variant | Predicate |
|---------|-----------|
| `broken/ban_leaks.als` | C-AVAIL-01 |
| `broken/injury_scoped.als` | C-AVAIL-02 |
| `broken/boundary_wipes_injury.als` | C-AVAIL-05 |
| `broken/yellow_outside_league.als` | C-AVAIL-06 |
| `broken/fifteen_hardcoded.als` | C-AVAIL-07 |
| `broken/ban_count_zero.als` | C-AVAIL-09 |
| `broken/forfeit_skips_serve.als` | C-AVAIL-09 |
| `broken/ban_print_mismatch.als` | C-AVAIL-10 |
| `broken/heal_skips_same_month.als` | C-AVAIL-12 |
| `broken/due_date_skewed.als` | C-AVAIL-13 |
| `broken/injury_row_duplicate.als` | C-AVAIL-14 |


The `Boundary` signature keeps a row set through the boundary, so
`boundary_wipes_injury.als` drops an open injury from the survivors and forces a
counterexample for `C_AVAIL_05`.

## Tier B

`tests/test_availability_constraints.gd` is the seeded corpus behind the Tier B claim
for C-AVAIL-01…03, C-AVAIL-05 and C-AVAIL-07: it draws injury and ban masks from
a fixed seed and asserts a ban stays in its competition, an injury applies in
every competition, the OUT list is the rows that apply, every shipped league
clamps the house cut-offs to its own last scheduled matchday, and short knocks
heal over seeded calendar moves including the season boundary. A seeded
boundary-crossing corpus seeds six open injuries, runs the boundary clear and a
crossing tick, and asserts each row carries its elapsed×rate tick into the new
season while a finished row leaves the player eligible.

## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/availability/model.als \
  --broken-from data/availability_plants.json
```

The drift gate is
`python tools/constraints/check.py --domain availability --check --alloy
tools/formal/availability/model.als`. It fails when a tier-C registry ID is
missing from the model, when the model declares an ID the registry does not
hold, or when a model assert carries no ID.
