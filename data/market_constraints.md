# Market constraints

The market's named invariants: what the ledger, the deal engine, the wage bill,
prizes and arrears must always hold true. This page is the prose view. The
machine view is `data/market_constraints.json`, and this file is that wiki
page's mirror, so both move in the same change. The checker
`python tools/constraints/domain_market.py --check --print-summary` fails when an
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
| C-FFP-04 | After season zero, a domestic club is embargoed exactly while its rolling headroom is below zero. | A, C |
| C-FFP-05 | At most one unapplied, unvoided row per club and target season; points equal the published deduction. | A, B, C |
| C-FFP-06 | A pending row books only at the season settle when the club is still in breach; a recovery before settle leaves no row. | A, B, C |
| C-FFP-07 | Apply at table start marks a pending row applied once; a recompute keeps the deduction. | A, C |
| C-FFP-08 | CLEAR PENDING voids only an unapplied row, stamps `voided_on` and `god`, never applies, never blocks the next booking, and never lifts a live embargo. | A, B, C |
| C-FFP-09 | A pending row names the club's domestic league in the target season; a promoted or relegated club takes the hit in the league it plays. | A, B, C |
| C-FFP-10 | A pending, unvoided row for season s+1 exists exactly when the club was in breach at the settle of s. | A, B, C |
| C-FFP-11 | The stored `ffp_state` equals the derived state after every check, and a state change writes exactly one news row. | A, C |
| C-DEAL-01 | Validator order: window, club, terms, consent, cash, `wage_budget`, ffp, list, and the same order runs at propose, agree and seal. | A |
| C-DEAL-02 | `signed`, money, contract, registration and the `signed` deal event commit in one transaction; news is a projection written after commit. | A, C |
| C-DEAL-03 | At most one live deal per player. | A |
| C-ELIG-01 | Selectable implies a registration row that is not `ineligible`, `pending` or `unlisted`. | A |
| C-ELIG-02 | League fixtures never cup-tie; one domestic cup never bars another; single-match supercups never cup-tie. | A, C |
| C-ELIG-03 | Cup-tied appearance iff pitch entry (starter or used substitute); unused bench and friendlies do not count; AUTO and WATCH agree. | A, B |
| C-ELIG-04 | FA Cup and other non-EFL domestic cups: at most two clubs per season and at most one club per round. | A, B, C |
| C-ELIG-05 | EFL Cup: the two-club season cap and no two different clubs in the semi-final stage; the final stays open inside the cap. | A, B, C |
| C-ELIG-06 | UEFA UCL/UEL/UECL are one pool: one fielded club unless qualifying-only or the post-league-phase List A exception applies. | A, B, C |
| C-ELIG-07 | Selectable for competition c iff registered, not ineligible/unlisted, and not cup-tied for c (extends C-ELIG-01). | A |
| C-ELIG-08 | Force never clears cup-tied; the XI still skips him and a deal may seal with the informational reason cup_tied. | A, C |
| C-ELIG-09 | A new season clears cup-ties; they do not carry the way bans can. | A, C |
| C-ELIG-10 | After any submission a list is at or under its ceiling, or `provisional` with a named blocking quota; it never reads `registered` while over the ceiling. | A, B |
| C-ELIG-11 | Leaving a player off a list never breaks a quota the club met before it and never leaves fewer than two listed keepers unless it already had fewer. | A, B |
| C-ELIG-12 | An unlisted player whose list has room and whose floors still hold is listed again at the next submission; no player stays unlisted for two submissions while his list has room. | A, B |
| C-ELIG-13 | No club stays provisional for two submissions when a legal shed exists. | A, B |
| C-ELIG-14 | No transfer or loan-in is refused for list occupancy or a homegrown, association-trained or club-trained shortfall; those codes appear only as registration outcomes. | A, B |
| C-ELIG-15 | A release charges the payoff to the club, leaves it at or above a playable squad and the keeper floor, and leaves the player a free agent who can be signed outside the window. | A, B |
| C-ELIG-16 | After a club's last league-phase fixture and through 4 February, a UEFA List A takes at most three new names; a fourth, or an over-25 addition without an unlist, reads `ineligible` even under force; the cup-tied exception needs the player on that list after this subsequent submission. | A |
| C-REG-01 | For every `signed` deal: active contract club = `to_club_id` = `player.club_id`, and a registration row exists in the buyer's domestic competition. | A |
| C-FORCE-01 | Force does not skip the window. | A, C |
| C-FORCE-02 | The force matrix holds row for row, including the arrears row: normal refuse, obligation refuse, force skip plus an `arrears_override` stamp. | A, B, C |
| C-FORCE-03 | Force and a failing list means `signed` and registration `ineligible`. | A, C |
| C-CLEAR-01 | While `clearance_pending`, no cash-kind ledger row exists for the deal, `signed` is not written, and the buyer's registration for it is `pending`. | A, B, C |
| C-CLEAR-02 | Entering clearance requires an open buying window; resolving on or after `clears_on` does not fail for a shut window, and a successful clear may seal after the window has closed. | A, C |
| C-CLEAR-03 | A clearance refusal fails `no_clearance` at the published fail share, closes the pending registration, and moves no cash. | A, B |
| C-CLEAR-04 | Force on `clearance_pending` skips the wait and the random refuse; a forced clear never fails with `no_clearance`, and a deal that entered clearance in-window is never re-refused for a closed window. | A, C |
| C-OBLIG-01 | An obligation conversion posts money once, sets `signed`, and is the only path allowed to skip window, cash and FFP without a force stamp. | A, B, C |
| C-OBLIG-02 | An option never auto-fires from a trigger alone: an option conversion is never a `loan_converted` deal unless god forced it. | A |
| C-OBLIG-03 | An obligation names a trigger: an obligation loan is never stored with an empty `trigger_kind`. | A |
| C-OBLIG-04 | An option conversion respects normal cash and FFP: it charges the buy fee through the ordinary permanent path and is never a forced obligation skip. | A |
| C-LOAN-01 | A non-converted loan posts no `fee` and no `amortisation` row; only the loan fee and wage-share kinds named in `market_rules.json`. | A |
| C-LOAN-02 | A loan conversion amortises `buy_fee` over `deal.years`; the schedule has exactly `deal.years` slices. | A, C |
| C-LOAN-03 | A loan has a clear end day: its end_date is present and later than its start_date. | A |
| C-LOAN-04 | A buy-out is settled before a return on the same day: a loan with a signed conversion is never also returned. | A |
| C-LOAN-05 | A recall is refused while a compulsory buy is live: a recalled loan never carries an obligation option. | A |
| C-LOAN-06 | A recall posts no fee and no amortisation row; it creates no deal. | A |
| C-LOAN-07 | A parent sale is refused while the loan is active: no signed deal names the parent as seller while the player is out on loan. | A |
| C-BOOT-01 | Bootstrap: cash >= 0, `annual_wages <= wage_budget`, FFP headroom >= 0 at `season_index = 0`. | A |
| C-CASH-01 | After a non-force, non-obligation commit, buyer cash >= 0. Force, obligation and the wage drain may go negative, and the next month tick surfaces that as arrears instead of silence. | A |
| C-WAGE-01 | An agree or seal whose projected bill (`annual_wages` minus the replaced wage times 52 plus `wage` times 52) would pass `wage_budget` fails with reason `wage_budget` and moves no cash. | A, B, C |
| C-WAGE-02 | A forced over-budget signing commits and writes, inside the commit transaction, one `deal_event` with reason `wage_budget_override`; the deal row carries `god = force`. No new column. | A, B, C |
| C-WAGE-03 | The month's posted `wage` rows times 12 equal `annual_wages` within rounding, and `wage_budget` is recomputed whenever `revenue_base` changes. | A, B, C |
| C-PRIZE-01 | Each paying competition posts prize per its shape and timing: league place at season end, cup and supercup by round as it settles, UEFA place, win and knockout as designed. | A, B, C |
| C-PRIZE-02 | Each payment is exactly one `kind=prize` line naming competition and place/round, and no other kind posts for the same competition event. | A, B, C |
| C-ARREARS-01 | After a month tick, the persisted `in_arrears` flag equals cash < 0 for every club with a `club_finance` row; a later tick that restores cash >= 0 clears it. | A, B, C |
| C-ARREARS-02 | While in arrears, `MarketRegistrationGate.admit` refuses an incoming registration with code `arrears`, except on the completeness top-up path or under a force stamp (reason `arrears_override`). | A, B, C |
| C-PERMIT-01 | A registration reads `ineligible` for `permit` exactly when the player's nationality is non-exempt for the club's association and his overall rating is under that association's published floor. Exemption is the association's own treaty set: England exempts only the UK and Ireland (Common Travel Area) post-Brexit, France exempts the EU/EEA, Switzerland, Samoa/ACP and EU-Association (Malaja) groups, Spain adds Samoa, and the Netherlands, Italy and Germany exempt the EU/EEA plus Switzerland. A matching association never fails. | A, B, C |
| C-PERMIT-02 | Every nationality string in the seed resolves in the published table (including Stateless), a nationality's full name and its code give the same answer, and the seed contains no blank nationality. | A |
| C-PERMIT-03 | An `ineligible` registration still takes a squad slot and still counts toward homegrown, association-trained and non-EU places on every list; the non-EU cap is per competition where the competition sets one (France: 4 in Ligue 1, 2 in Ligue 2) and per association otherwise (Spain 3, Italy 2, Germany 0). | A |
| C-PERMIT-04 | No deal is refused for `permit`; the inspector's preview equals the commit's verdict. | A |
| C-DATA-01 | Every seeded domestic competition resolves an explicit market row: a league carries a revenue multiplier, a ticket price and a prize pool; a cup carries a cup prize pool; a supercup carries a supercup prize pool. None falls silently to a default. | A |

## Plant corpus

`data/market_plants.json` names every known-defect plant once: `name`,
`expected` `C-*` ids, `scope`, `sql` (each string binds `?` to the deal; a
`{sql, binds}` object names its arguments), typed
`overrides`, the sandbox month flags, and for tier-C plants an `alloy.broken`
stem under `tools/formal/market/broken/`. A plant flagged `miss` is the
must-miss control: its SQL touches no checked column, so it must never report
its id. The oracle sandbox, the fuzz verb, the constraint tests and
`tools/formal/alloy_check.py --broken-from` all read it, so one plant name always means
the same breach story. `--plant` runs the clean scan first; a save that already
reports the expected id fails with `dirty_save`. `--check` and `--plants` fail
when a plant id is absent from the registry, a scope is unknown, a mapped
broken variant is missing, a variant has no plant, the corpus holds no control,
or a consumer keeps its own plant table.

## Where the rules live

- Deals and the commit: [Transfers](transfers).
- The ledger, the measure, the `KIND` to FFP assignment and amortisation:
  [Finances](finances).
- The decision that names the set: [DR-20261129-04](dr-20261129-04).

## For agents

- Registry: `data/market_constraints.json`; mirror: this page.
- Checker: `python tools/constraints/domain_market.py --check --print-summary`,
  `--alloy tools/formal/market/model.als`, `--oracle <file>`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
