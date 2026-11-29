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
| C-ELIG-02 | League fixtures never cup-tie; one domestic cup never bars another; single-match supercups never cup-tie. | A, C |
| C-ELIG-03 | Cup-tied appearance iff pitch entry (starter or used substitute); unused bench and friendlies do not count; AUTO and WATCH agree. | A, B |
| C-ELIG-04 | FA Cup and other non-EFL domestic cups: at most two clubs per season and at most one club per round. | A, B, C |
| C-ELIG-05 | EFL Cup: the two-club season cap and no two different clubs in the semi-final stage; the final stays open inside the cap. | A, B, C |
| C-ELIG-06 | UEFA UCL/UEL/UECL are one pool: one fielded club unless qualifying-only or the post-league-phase List A exception applies. | A, B, C |
| C-ELIG-07 | Selectable for competition c iff registered, not ineligible/unlisted, and not cup-tied for c (extends C-ELIG-01). | A |
| C-ELIG-08 | Force never clears cup-tied; the XI still skips him and a deal may seal with the informational reason cup_tied. | A, C |
| C-ELIG-09 | A new season clears cup-ties; they do not carry the way bans can. | A, C |
| C-REG-01 | For every `signed` deal: active contract club = `to_club_id` = `player.club_id`, and a registration row exists in the buyer's domestic competition. | A |
| C-FORCE-01 | Force does not skip the window. | A, C |
| C-FORCE-02 | The force matrix holds, row for row. | A, B, C |
| C-FORCE-03 | Force and a failing list means `signed` and registration `ineligible`. | A, C |
| C-OBLIG-01 | An obligation conversion posts money once, sets `signed`, and is the only path allowed to skip window, cash and FFP without a force stamp. | A, B, C |
| C-LOAN-01 | A non-converted loan posts no `fee` and no `amortisation` row; only the loan fee and wage-share kinds named in `market_rules.json`. | A |
| C-LOAN-02 | A loan conversion amortises `buy_fee` over `deal.years`; the schedule has exactly `deal.years` slices. | A, C |
| C-BOOT-01 | Bootstrap: cash >= 0, `annual_wages <= wage_budget`, FFP headroom >= 0 at `season_index = 0`. | A |
| C-CASH-01 | After a non-force, non-obligation commit, buyer cash >= 0; force and obligation may go negative and surface as arrears at the next month tick. | A |
| C-WAGE-01 | Agree and seal refuse when the projected annual bill exceeds `wage_budget` (reason `wage_budget`). | A |
| C-WAGE-02 | Force skips the wage check and records the override durably on the deal row (reason `wage_budget` plus `god = force`). | A |
| C-WAGE-03 | Posted month `wage` rows times 12 = `annual_wages` within rounding, and `wage_budget` is recomputed whenever `revenue_base` changes. | deferred #593 |
| C-PRIZE-01 | Each paying competition posts prize per its shape and timing: league place at season end, cup and supercup by round as it settles, UEFA place, win and knockout as designed. | deferred #597 |
| C-PRIZE-02 | Each payment is exactly one `kind=prize` line naming competition and place/round, and no other kind posts for the same competition event. | deferred #597 |
| C-ARREARS-01 | After a month tick, cash < 0 means in arrears; cash >= 0 means clear. | deferred #599 |
| C-ARREARS-02 | Arrears refuses an incoming registration (code `arrears`) unless the completeness exemption or a force stamp applies. | deferred #599 |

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
