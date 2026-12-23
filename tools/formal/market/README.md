# Market Alloy model

The Tier C proof for the market constraint registry. The model lives here, at
`tools/formal/market/`, and runs on CI tier 2 only.

## Scope

`model.als` declares these predicates and checks them at a finite scope:

| Predicate | Signature or assert |
|-----------|---------------------|
| C-MONEY-01 | `money01`, `C_MONEY_01` |
| C-MONEY-02 | `money02`, `C_MONEY_02` |
| C-MONEY-03 | `money03`, `C_MONEY_03` |
| C-AMORT-01 | `amort01`, `C_AMORT_01` |
| C-AMORT-03 | `amort03`, `C_AMORT_03` |
| C-DEAL-02 | `deal02`, `C_DEAL_02` |
| C-FORCE-01 | `force01`, `C_FORCE_01` |
| C-FORCE-02 | `force02`, `C_FORCE_02` |
| C-FORCE-03 | `force03`, `C_FORCE_03` |
| C-CLEAR-01 | `clear01`, `C_CLEAR_01` |
| C-OBLIG-01 | `oblig01`, `C_OBLIG_01` |
| C-LOAN-02 | `loan02`, `C_LOAN_02` |
| C-WAGE-01 | `wage01`, `C_WAGE_01` |
| C-WAGE-02 | `wage02`, `C_WAGE_02` |
| C-WAGE-03 | `wage03`, `C_WAGE_03` |
| C-ARREARS-01 | `arrears01`, `C_ARREARS_01` |
| C-ARREARS-02 | `arrears02`, `C_ARREARS_02` |
| C-PERMIT-01 | `permit01`, `C_PERMIT_01` |
| C-PRIZE-01 | `prize01`, `C_PRIZE_01` |
| C-PRIZE-02 | `prize02`, `C_PRIZE_02` |
| C-CLEAR-02 | `clear02`, `C_CLEAR_02` |
| C-CLEAR-04 | `clear04`, `C_CLEAR_04` |
| C-FFP-04 | `ffp04`, `C_FFP_04` |
| C-FFP-05 | `ffp05`, `C_FFP_05` |
| C-FFP-06 | `ffp06`, `C_FFP_06` |
| C-FFP-07 | `C_FFP_07` |
| C-FFP-08 | `ffp08`, `C_FFP_08` |
| C-FFP-09 | `C_FFP_09` |
| C-FFP-10 | `C_FFP_10` |
| C-FFP-11 | `ffp11`, `C_FFP_11` |
| C-ELIG-21 | `jleague21`, `C_ELIG_21` |
| C-ELIG-22 | `kleague22`, `C_ELIG_22` |

Signatures: `Deal`, `Club`, `Season`, `Player`, `ForceStamp`, `Slice`, `Row`,
`Event`, `Registration`, `Rollback`, plus the wage, arrears, prize, permit and clearance
signatures `WageBook`, `Wallet`, `OverrideStamp`, `PrizeBook`, `Permit` and `Clearance`. The deal commands keep
`4 Deal, 3 Club, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
2 Rollback, 3 ForceStamp, 8 Int`; the wage and arrears checks run alone at
`3 WageBook` / `3 Wallet` / `3 OverrideStamp, 4 Int`, the prize checks at
`3 Club, 3 PrizeBook, 3 Int`, and the clearance checks at `3 Clearance, 4 Int` so the
shared universe does not grow. Every other explicit check carries `0 Clearance` so the
new signature never widens it. The J.League cap check runs alone at `3 JNation, 4 JComp, 8 JPlayer,
3 JSheet, 5 Int` with one `Sanction` so the FFP population fact stays satisfiable;
every other check carries `0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation`. The K League cap check runs at the sanity scope with one
`Sanction`; its `KSheet` atoms are `lone` sigs, so no other check needs a new bound. Raise a bound
only when a predicate needs it, and record the reason here.

## Broken variants

Each variant removes one fact. CI requires a counterexample; a variant with no
counterexample fails the job.

| Variant | Predicate |
|---------|-----------|
| `broken/signed_after_commit.als` | C-MONEY-02 |
| `broken/one_shot_amort.als` | C-AMORT-01 |
| `broken/bonus_uncounted.als` | C-FFP-02 |
| `broken/wage_skipped.als` | C-WAGE-01 |
| `broken/arrears_ignored.als` | C-ARREARS-01 |
| `broken/tv_twin.als` | C-PRIZE-02 |
| `broken/permit_voided.als` | C-PERMIT-04 |
| `broken/clearance_pending_cash.als` | C-CLEAR-01 |
| `broken/ffp_embargo_off.als` | C-FFP-04 |
| `broken/ffp_stacked_rows.als` | C-FFP-05 |
| `broken/ffp_void_applied.als` | C-FFP-08 |
| `broken/ffp_state_drift.als` | C-FFP-11 |
| `broken/mystery_kind.als` | C-MONEY-01 |
| `broken/rollback_drift.als` | C-MONEY-03 |
| `broken/amort_after_disposal.als` | C-AMORT-03 |
| `broken/ffp_season_zero_pending.als` | C-FFP-06 |
| `broken/ffp_applied_voided.als` | C-FFP-07 |
| `broken/ffp_cup_league.als` | C-FFP-09 |
| `broken/ffp_pending_room.als` | C-FFP-10 |
| `broken/deal_signed_no_event.als` | C-DEAL-02 |
| `broken/force_closed_window.als` | C-FORCE-01 |
| `broken/force_window_reason.als` | C-FORCE-02 |
| `broken/force_list_eligible.als` | C-FORCE-03 |
| `broken/oblig_unsigned.als` | C-OBLIG-01 |
| `broken/loan_slice_mismatch.als` | C-LOAN-02 |
| `broken/wage_override_silent.als` | C-WAGE-02 |
| `broken/wage_annual_drift.als` | C-WAGE-03 |
| `broken/arrears_gate_skip.als` | C-ARREARS-02 |
| `broken/prize_missing_line.als` | C-PRIZE-01 |
| `broken/clearance_late_open.als` | C-CLEAR-02 |
| `broken/clearance_force_refuse.als` | C-CLEAR-04 |
| `broken/permit_floor_mismatch.als` | C-PERMIT-01 |
| `broken/elig_league_appearance.als` | C-ELIG-02 |
| `broken/elig_third_club.als` | C-ELIG-04 |
| `broken/elig_efl_semi.als` | C-ELIG-05 |
| `broken/elig_pool_two_clubs.als` | C-ELIG-06 |
| `broken/elig_pool_after_group.als` | C-ELIG-08 |
| `broken/elig_uefa_season.als` | C-ELIG-09 |
| `broken/elig_jleague_bench_cap.als` | C-ELIG-21 |
| `broken/elig_kleague_cross_cap.als` | C-ELIG-22 |
| `broken/elig_kleague_cup_cap.als` | C-ELIG-22 |

## Run

```bash
python tools/formal/alloy_check.py --jar /path/to/alloy.jar \
  --model tools/formal/market/model.als \
  --broken signed_after_commit=tools/formal/market/broken/signed_after_commit.als \
  --broken one_shot_amort=tools/formal/market/broken/one_shot_amort.als \
  --broken bonus_uncounted=tools/formal/market/broken/bonus_uncounted.als \
  --broken wage_skipped=tools/formal/market/broken/wage_skipped.als \
  --broken arrears_ignored=tools/formal/market/broken/arrears_ignored.als \
  --broken tv_twin=tools/formal/market/broken/tv_twin.als
```

The drift gate is
`python tools/constraints/check.py --domain market --check --alloy tools/formal/market/model.als`.
It fails when a tier-C registry ID is missing from the model, when the model
declares an ID the registry does not hold, or when a model assert carries no ID.
