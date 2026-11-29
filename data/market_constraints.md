# Market constraints

The market's named invariants: what the ledger, the deal engine, the wage bill,
prizes and arrears must always hold true. This page is the prose view. The
machine view is `data/market_constraints.json`, and this file is that wiki
page's mirror, so both move in the same change. The checker
`python tools/check_market_constraints.py --check --print-summary` fails when an
ID is on one side and not the other, when an ID repeats, when an entry has
neither tiers nor a deferral, or when a tier is not A, B or C.

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/market/` | CI tier 2, never the merge gate |

A predicate with no tier is deferred, and its `unblocked_by` issue carries the
rule it waits on. Deferred predicates are still named here; the oracle's own
deferred table may only name them.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-MONEY-01 | Cash kinds move `club_finance.cash`; amortisation never does; every `club_ledger.kind` is in `MarketFinance.KINDS` and in exactly one of cash or non-cash. | A, B, C |
| C-MONEY-02 | No durable cash movement for a deal unless the deal is durable as `signed`, written in the same transaction. Atomicity, not ordering. | A, B, C |
| C-MONEY-03 | A rolled-back commit leaves total cash across all clubs and the total `club_ledger` row count unchanged. | A, C |
| C-MONEY-04 | Per `deal_id`, cash-kind amounts sum to zero across all clubs. | A, B |
| C-MONEY-05 | Display currency never changes stored pounds. | A |
| C-AMORT-01 | Fee F over N years posts exactly N season slices on the buyer, each `floor(F/N)` except the last = `F - (N-1)*floor(F/N)`; the sum is F. | A, B, C |
| C-AMORT-02 | The FFP measure sums amortisation rows whose `season_index` falls in the rolling window. | A |
| C-AMORT-03 | Amortisation stops at disposal: no slice posts for a season after a permanent sale or release, and the remaining book value is written off once in the disposal season. | A, B, C |
| C-FFP-01 | Commit headroom and the finance sheet call the same measure function and read the same terms. | A |
| C-FFP-02 | Projected commit cost = `amort(fee, years) + wage*52 + agent_fee + signing_bonus + solidarity + training`: every cash cost the deal posts in the signing season. | A, B |
| C-FFP-03 | `KIND` to FFP term is total and single-valued: no kind is unmapped and none is double-counted. | A |
| C-DEAL-01 | Validator order: window, club, terms, consent, cash, `wage_budget`, ffp, list, and the same order runs at propose, agree and seal. | A |
| C-DEAL-02 | `signed`, money, contract, registration and the `signed` deal event commit in one transaction; news is a projection written after commit. | A, C |
| C-DEAL-03 | At most one live deal per player. | A |
| C-ELIG-01 | Selectable implies registration not ineligible and list/permit ok. | A |
| C-REG-01 | For every `signed` deal: active contract club = `to_club_id` = `player.club_id`, and a registration row exists in the buyer's domestic competition. | A |
| C-FORCE-01 | Force does not skip the window. | A, C |
| C-FORCE-02 | The force matrix holds row for row, including the arrears row: normal refuse, obligation refuse, force skip plus an `arrears_override` stamp. | A, B, C |
| C-FORCE-03 | Force and a failing list means `signed` and registration `ineligible`. | A, C |
| C-OBLIG-01 | An obligation conversion posts money once, sets `signed`, and is the only path allowed to skip window, cash and FFP without a force stamp. | A, B, C |
| C-LOAN-01 | A non-converted loan posts no `fee` and no `amortisation` row; only the loan fee and wage-share kinds named in `market_rules.json`. | A |
| C-LOAN-02 | A loan conversion amortises `buy_fee` over `deal.years`; the schedule has exactly `deal.years` slices. | A, C |
| C-BOOT-01 | Bootstrap: cash >= 0, `annual_wages <= wage_budget`, FFP headroom >= 0 at `season_index = 0`. | A |
| C-CASH-01 | After a non-force, non-obligation commit, buyer cash >= 0. Force, obligation and the wage drain may go negative, and the next month tick surfaces that as arrears instead of silence. | A |
| C-WAGE-01 | An agree or seal whose projected bill (`annual_wages` minus the replaced wage times 52 plus `wage` times 52) would pass `wage_budget` fails with reason `wage_budget` and moves no cash. | A, B, C |
| C-WAGE-02 | A forced over-budget signing commits and writes, inside the commit transaction, one `deal_event` with reason `wage_budget_override`; the deal row carries `god = force`. No new column. | A, B, C |
| C-WAGE-03 | The month's posted `wage` rows times 12 equal `annual_wages` within rounding, and `wage_budget` is recomputed whenever `revenue_base` changes. | A, B, C |
| C-PRIZE-01 | Each paying competition posts prize per its shape and timing: league place at season end, cup and supercup by round as it settles, UEFA place, win and knockout as designed. | A |
| C-PRIZE-02 | Each payment is exactly one `kind=prize` line naming competition and place/round, and no other kind posts for the same competition event. | A |
| C-ARREARS-01 | After a month tick, the persisted `in_arrears` flag equals cash < 0 for every club with a `club_finance` row; a later tick that restores cash >= 0 clears it. | A, B, C |
| C-ARREARS-02 | While in arrears, `MarketRegistrationGate.admit` refuses an incoming registration with code `arrears`, except on the completeness top-up path or under a force stamp (reason `arrears_override`). | A, B, C |

## Tier A: the runtime oracle

`scripts/sim/market/market_constraints.gd` reads the registry and delegates to
one file per family under `scripts/sim/market/constraints/`. It is check only:
it writes no ledger, deal or registration row, and it runs after the commit,
never inside it, so it can never change an outcome.

| Scope | Runs after | What it reads |
|-------|-----------|---------------|
| `deal` | a commit, and a clearance seal | one bundle: the deal row, its ledger rows, its schedule, its events |
| `world` | a season rollover | every club and up to 400 signed deals |
| `month` | a month tick | nothing yet: C-ARREARS-01 is deferred to #599 |
| `rollback` | a rolled back commit | total cash and the ledger's high-water mark, armed before `BEGIN` |
| `boot` | a save's bootstrap | C-BOOT-01 over the fresh finance rows |

The oracle's `DEFERRED` table must equal the registry's deferred set:
`python tools/check_market_constraints.py --check --oracle
scripts/sim/market/market_constraints.gd` fails in either direction.

**Severity.** Tests and the sandbox hard fail (non-zero exit, failed assert).
Debug builds assert on the first breach. A release build records the breach
once per `(predicate, deal_id)` in `save_meta['constraint_breaches']`, capped at
64, and never crashes. `MarketConstraints.assert_on_breach` is the switch the
sandbox and the suite turn off so a planted breach is reported, not fatal.

**Proving it is not vacuous.** `tests/test_market_constraints.gd` plants a
breach for every tiered ID and asserts the ID is reported; without the plant
the same scan is clean. Two plants ship in the verb:

```bash
market_sim constraints --scope deal --plant signed_after_commit   # C-MONEY-02
market_sim constraints --scope deal --plant one_shot_amort        # C-AMORT-01
```

**Cost.** `--bench` prints `after_deal` (best of nine) and the world scope (best
of three). The bound is 2 ms and 400 ms. The deal scope reads one bundle of
five statements; everything that needs a club-wide measure (C-AMORT-02,
C-FFP-01, C-FFP-03, C-WAGE-*) runs at the rollover instead.

**C-FFP-02 is now complete.** `MarketFFP.projected_cost` costs the amortisation,
the wage, the agent fee, the signing bonus, solidarity and training; the commit
gate and the oracle read the same function. Before this level a bonus-only
signing passed the FFP gate and still moved headroom.

## Where the rules live

- Deals and the commit: [Transfers](transfers).
- The ledger, the measure, the `KIND` to FFP assignment and amortisation:
  [Finances](finances).
- The decision that names the set: [DR-20261129-04](dr-20261129-04).

## For agents

- Registry: `data/market_constraints.json`; mirror: this page.
- Checker: `python tools/check_market_constraints.py --check --print-summary`,
  `--alloy tools/formal/market/model.als`, `--oracle <file>`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
