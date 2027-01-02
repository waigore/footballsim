# Market constraints

The market's named invariants: what the ledger, the deal engine, the wage bill,
prizes and arrears must always hold true. This page is the prose view. The
machine view is `data/market_constraints.json`, and this file is that wiki
page's mirror, so both move in the same change. The checker
`python tools/constraints/check.py --domain market --check --print-summary` fails when an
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
| C-FFP-06 | A pending row books only at the season settle when the club is still in breach; a recovery before settle leaves no row; a capped league's `salary_cap` row follows C-ELIG-20 instead. | A, B, C |
| C-FFP-07 | Apply at table start marks a pending row applied once; a recompute keeps the deduction. | A, C |
| C-FFP-08 | CLEAR PENDING voids only an unapplied row, stamps `voided_on` and `god`, never applies, never blocks the next booking, and never lifts a live embargo. | A, B, C |
| C-FFP-09 | A pending row names the club's domestic league in the target season; a promoted or relegated club takes the hit in the league it plays. | A, B, C |
| C-FFP-10 | A pending, unvoided row for season s+1 exists exactly when the club was in breach at the settle of s; a `salary_cap` row follows C-ELIG-20 instead. | A, B, C |
| C-FFP-11 | The stored `ffp_state` equals the derived state after every check, and a state change writes exactly one news row. | A, C |
| C-DEAL-01 | Validator order: window, club, terms, consent, cash, `wage_budget`, ffp, list, and the same order runs at propose, agree and seal. | A |
| C-DEAL-02 | `signed`, money, contract, registration and the `signed` deal event commit in one transaction; news is a projection written after commit. | A, C |
| C-DEAL-03 | At most one live deal per player. | A |
| C-DEAL-04 | Every signed deal leaves the player at the buying club: `player.club_id = to_club_id` at signing and after. | A |
| C-CLAUSE-01 | An AI opening or joining permanent bid for a player whose contract in force when the bid opened had a positive release clause R never has fee > R; the opening fee is `min(ordinary fee, R)`. Exception: when joining an open war where another club already has an active bid at or above R, the AI may bid up to its ordinary fee, still bounded by valuation × `min(bid multiplier, need ceiling)` and `85%` of budget. | A, B |
| C-CLAUSE-02 | For every stored `market_bid` row, `clause_met = 1` exactly when the player's release clause R on the contract in force when the bid opened is positive and the stored fee `>= R`; a join or raise that changes the fee recomputes `clause_met`. | A, B |
| C-CLAUSE-03 | For every `player_contract` row written under the new release-clause rule (rows above the save's `clause_rule_from_rowid` marker; legacy rows and saves with no marker are exempt), a contract whose employer association is in `prohibited_associations` has `release_clause = 0`; a contract whose employer association is in `mandatory_associations` has `release_clause > 0`; any positive clause is at least `clause.floor` and is rounded to the configured step; and at the creation checkpoint the stored clause equals `MarketClauses.price(player, club, start_date, end_date, save_seed, potential)`, so it lies in the configured `1.5×–2.0×` creation-valuation band (up to `2.25×` for an eligible U21 prospect) and is never below `1.5×` creation valuation. | A, B |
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
| C-ELIG-17 | Turkey's domestic A-lists obey TFF registration law: TSL holds at most 28 slot-counted players, 14 foreigners and 10 senior foreigners with at least 14 Turkish players; TL1 holds at most 28, 8 foreigners and 6 senior foreigners with at least 18 Turkish players; under-21 players take no slot but still count as foreign; a list over a cap reads provisional or short rather than registered, and repair sheds only excess foreigners while keeping the Turkish and two-keeper floors. | A |
| C-ELIG-18 | Norway's domestic A-lists obey NFF registration law: an Eliteserien or OBOS-ligaen list holds at most nine players who are neither Norwegian-association-trained nor trained at a Norwegian club; an over-cap signing lands unregistered with the reason `non_local_cap` rather than being refused, a list over the cap reads provisional rather than registered, and repair sheds only non-locally-trained players while keeping the two-keeper floor. | A |
| C-ELIG-19 | A-League Men lists obey the visa rules: at most five visa players, of whom at most two are under 20, where an Australian club's locals are Australians and a New Zealand club's locals are Australians and New Zealanders; every player counts toward the 23-player roster with no under-21 exemption; an over-cap signing lands unregistered with the reason `visa_cap` or `visa_u20_cap` rather than being refused, a list over a visa cap reads provisional rather than registered, a list under 18 reads short, and repair sheds under-20 visa players before other visa players while keeping the two-keeper floor; between the mid-June rollover and the 24 June window a list may wait for its next in-window submission. | A, B |
| C-ELIG-20 | A-League Men lists obey the A$3.0m salary cap: registered players' annual wages, net of one marquee (the god-pinned registered player, else the highest-paid registered player), stay at or under £1,500,000; seeded clubs open under the cap; an over-cap signing lands unregistered with the reason `salary_cap` rather than being refused, a list over the cap reads provisional rather than registered, repair sheds non-marquee registered players highest wage first after both visa cures, and a club still provisional over the cap at the season settle books a six-point `season_penalty` with the reason `salary_cap` for the next season. | A, B |
| C-ELIG-21 | J1 League and J2 League matchday squads obey the J.League foreign cap: J1 names at most five and J2 at most four foreign players, where Japanese players and the Partner Nations (Thailand, Vietnam, Myanmar, Cambodia, Singapore, Indonesia, Malaysia and Qatar) are not foreign; the Emperor's Cup and the Levain Cup carry no cap; a club with fewer than seven home players may add foreigners only up to the seven-player floor. | A, B, C |
| C-ELIG-22 | K League 1 and K League 2 matchday squads obey the K League foreign cap: K League 1 names at most five and K League 2 at most four foreign players, where South Korean players are not foreign and a foreign goalkeeper is allowed and counts like any other foreigner; both clubs in a cross-tier promotion-relegation tie name at most four, the tie running under K League 2's cap; in the Korea Cup each club keeps its own league's cap (five for a K League 1 club, four for a K League 2 club) and stub clubs carry no cap; a club with fewer than seven home players may add foreigners only up to the seven-player floor. | A, B, C |
| C-ELIG-23 | Allsvenskan, Superettan and Svenska Cupen league clubs obey the SvFF matchday homegrown rule: at least half of the named matchday squad (starting eleven plus bench), a strict majority when the squad is odd, is Swedish association-trained or club-trained, and at most nine named players are non-homegrown; the rule gives way by the smallest amount needed only when keeping it would leave fewer than seven fit players; stub clubs and other competitions carry no rule. | A, B |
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
| C-PERMIT-03 | An `ineligible` registration still takes a squad slot and still counts toward homegrown, association-trained and non-EU places on every list; the non-EU cap is per competition where the competition sets one (France: 4 in Ligue 1, 2 in Ligue 2; Greece: 8 in the Super League of which 5 may be senior, and 5 in the second division) and per association otherwise (Spain 3, Italy 2, Germany 0). | A |
| C-PERMIT-04 | No deal is refused for `permit`; the inspector's preview equals the commit's verdict. | A |
| C-DATA-01 | Every seeded domestic competition resolves an explicit market row: a league carries a revenue multiplier, a ticket price and a prize pool; a cup carries a cup prize pool; a supercup carries a supercup prize pool. Continental and friendly competitions and installed custom competitions are out of scope; custom competitions use the default market rows. None of the seeded competitions falls silently to a default. | A |
| C-NEWS-01 | Saga key uniqueness: every deal/war-keyed transfer `interest_event` row resolves to its saga's single key (`war|war_id` when the deal has a `war_id`, else `deal|deal_id`); no saga key maps to more than one move. | A, B |
| C-NEWS-02 | Unregistered fold: an `UNREGISTERED` event with deal/war context shares its saga key with a `signed`, `forced` or `war_resolved` event of the same saga; an `UNREGISTERED` event without deal context (orphan) stays standalone. | A, B |
| C-NEWS-03 | One move per saga: every event of one saga describes the same seller, buyer and player move (per-row perspective may permute the two clubs); the rendered direction is seller → buyer. | A, B |
| C-NEWS-04 | Null-safe render: no rendered Interest News detail contains `<null>`, an empty counterparty arrow, or a lone `→`; club-only events render club-only prose. | A |
| C-NEWS-05 | Per-saga dedupe: each `UNREGISTERED` stage with deal/war context keeps a saga-scoped dedupe key, so two different deals for the same player and club that both fail registration yield two `UNREGISTERED` stages (one per saga key). | A |
| C-RAT-01 | Every non-empty `rationale` stored on a bid, deal or loan is a valid v1 snapshot: a known track, bounded player, buyer position-group (at most four incumbents, severity in `0.0..1.0`) and finance blocks, a `prospect` block iff the track is `prospect`, a `loan` block matching `dev_loan` or `option_exercise`, and an optional `release_clause` block that, when present, is an object with a whole-number `amount > 0`, boolean `met` and `capped` flags, `met == (finance.fee >= amount)`, and `capped` true only when `met` is true and `finance.fee == amount`; and an optional `pricing` block that, when present, is an object with whole-number `base_value` in `0..player.value`, numeric `potential_mult` in `1.0..valuation.potential.cap`, numeric `ask_mult` in `0.0..seller_pricing.max_ask_mult`, whole-number `refusal_floor >= 0`, and `factors` as a list of unique strings from the five canonical codes in canonical order with `homegrown_prospect` and `prized_prospect` mutually exclusive, where a listed player carries no factors and a zero refusal floor (snapshots omitting `pricing` remain valid). | A, B |
| C-RAT-02 | Every AI-created bid, non-god AI deal and AI loan records a non-empty valid rationale at creation; legacy pre-migration rows and direct god creations are exempt. | A, B |
| C-RAT-03 | When a bidding war settles into a deal or loan, the resulting record's rationale matches the winning bid's frozen rationale verbatim. | A, B |
| C-FAST-01 | Fast transfer-window checkpoints are idempotent per association and window marker, deterministic for the save seed, association and window id, only move players between Fast clubs and free agents (never from Full clubs or players in a live deal, war or loan), leave every moved player at one club with a unique 1..99 shirt number, an active contract at the destination and the prior contract marked moved, write zero deal, ledger, war or bid rows, and leave every selling Fast club with at least 18 senior players and 2 senior goalkeepers. | A, B |
| C-VAL-01 | For every evaluated player, market value `>=` base value; a positive-value player aged at most `valuation.potential.max_age` whose potential exceeds current overall by at least `valuation.potential.min_gap` is worth more than base value and no more than `round(base value × valuation.potential.cap)`; any other player is worth exactly base value; and `weekly_wage` derives solely from base value, never inflated by the potential multiplier. | A, B |
| C-SELL-01 | Seller pricing holds for every permanent AI transfer: a listed player bypasses refusal with no factors, a zero refusal floor and `ask_mult <= 1.0`; an unlisted player never carries both `homegrown_prospect` and `prized_prospect`, lists unique canonical factors, is never discounted below worth when `homegrown_prospect`, `prized_prospect`, `key_star` or `wealthy_seller` applies, keeps a homegrown or domestic-rival refusal floor at or above `seller_pricing.protected_refusal_floor` times player value, and records no fee below the refusal floor unless a release clause was met; live evaluations honour listed bypass, protected pricing, symmetric domestic-rival detection and refusal-floor bounds. | A, B |

## Tier A: the runtime oracle

`scripts/sim/market/market_constraints.gd` reads the registry and delegates to
one file per family under `scripts/sim/market/constraints/`. It is check only:
it writes no ledger, deal or registration row, and it runs after the commit,
never inside it, so it can never change an outcome.

| Scope | Runs after | What it reads |
|-------|-----------|---------------|
| `deal` | a commit, and a clearance seal | one bundle: the deal row, its ledger rows, its schedule, its events |
| `world` | a season rollover | every club and up to 400 signed deals |
| `month` | a month tick | the posted `wage` line and the budget anchor (C-WAGE-03), the persisted arrears flag and the gate's answer (C-ARREARS-01/02) |
| `rollback` | a rolled back commit | total cash and the ledger's high-water mark, armed before `BEGIN` |
| `boot` | a save's bootstrap | C-BOOT-01 over the fresh finance rows |
| `permit` | the seed audit and the permit plants | every registration's permit verdict, the whole seed's nationality table (C-PERMIT-02), and the ineligible signings' slots (C-PERMIT-03) |
| `news` | the interest-news write and plant checks | `interest_event` rows, `deal`/`market_war` context and the saga copy render |

The oracle's `DEFERRED` table must equal the registry's deferred set:
`python tools/constraints/check.py --domain market --check --oracle
scripts/sim/market/market_constraints.gd` fails in either direction.

**Severity.** Tests and the sandbox hard fail (non-zero exit, failed assert).
Debug builds assert on the first breach. A release build records the breach
once per `(predicate, deal_id)` in `save_meta['constraint_breaches']`, capped at
64, and never crashes. `MarketConstraints.assert_on_breach` is the switch the
sandbox and the suite turn off so a planted breach is reported, not fatal.

**Proving it is not vacuous.** `tests/test_market_constraints.gd` plants a
breach for every tiered ID and asserts the ID is reported; without the plant
the same scan is clean. Every plant lives once in `data/market_plants.json`
(88 plants) and is loaded by `MarketPlants`, so the sandbox, the fuzz verb, the
suite and the Alloy gate share one name per defect. One plant, `control_noop`,
is flagged `miss`: its SQL touches only `deal.war_id`, a column no family
reads, so it must never report its id — the must-miss control that proves the
other plants do not catch by accident. `--plant` runs the clean scan first; a
save that already reports the expected id fails with `dirty_save` instead of
counting the plant caught.

```bash
market_sim constraints --plant signed_after_commit            # C-MONEY-02
market_sim constraints --plant one_shot_amort                 # C-AMORT-01
market_sim constraints --plant missing_prize                  # C-PRIZE-01
market_sim constraints --plant tv_twin                        # C-PRIZE-02
market_sim constraints --plant silent_red_cash                # C-ARREARS-01
market_sim constraints --plant permit_voided                  # C-PERMIT-04
market_sim constraints --plant permit_seed_blank              # C-PERMIT-02
market_sim constraints --plant permit_slot_shed               # C-PERMIT-03
market_sim constraints --plant listing_over_reads_registered  # C-ELIG-10
market_sim constraints --plant listing_keep_only_one_keeper    # C-ELIG-11
market_sim constraints --plant listing_unlisted_with_room     # C-ELIG-12
market_sim constraints --plant listing_stale_provisional      # C-ELIG-13
market_sim constraints --plant listing_signed_reason          # C-ELIG-14
market_sim constraints --plant listing_release_too_deep       # C-ELIG-15
market_sim constraints --plant control_noop                   # held, not caught
market_sim constraints --plant ghost_plant                    # unknown_plant, exit 1
```

## Plant corpus

`data/market_plants.json` is the cross-tier defect story: one `name` per known
defect, its `expected` `C-*` id(s), the `scope` it is scanned at, `sql` (a string
binds `?` to the deal; a `{sql, binds}` object names its arguments), typed
`overrides`, the sandbox drive flags (`month`, `red`, `silent`, `gate`,
`prize`, `fuzz`), the `miss` control flag and, for tier-C plants, an
`alloy.broken` stem under `tools/formal/market/broken/`. Alloy linkage is
map-only — no stub generation from SQL — and
`tools/formal/alloy_check.py --broken-from data/market_plants.json` turns the maps into
the tier-2 variant list, so no workflow keeps a second one.

`python tools/constraints/check.py --domain market --check` and `--plants` fail when a
plant id is not in the registry or is deferred, when a scope is not one the
oracle declares, when a mapped broken variant is missing, when a broken variant
has no plant, when the corpus holds no `miss` control, or when a consumer
(`constraints.gd`, `fuzz.gd`, the constraint suite) drops the corpus, keeps its
own plant table, or probes a name the corpus lacks. `--oracle` fails closed when
the oracle file or its `DEFERRED` table is missing.

**Cost.** `--bench` prints `after_deal` (best of nine) and the world scope (best
of three). The bound is 2 ms and 400 ms. The deal scope reads one bundle of
five statements; everything that needs a club-wide measure (C-AMORT-02,
C-FFP-01, C-FFP-03, C-WAGE-*) runs at the rollover instead.

**Tier B and C.** The seeded fuzz (`market_sim fuzz`) covers one `wage_budget`
refusal, one forced wage override, one arrears refusal, one completeness
exemption and one release-clause bid, and the run fails when any is missing.
The Alloy model declares `C-WAGE-*` and `C-ARREARS-*` on their own small
signatures; `broken/wage_skipped.als` and `broken/arrears_ignored.als` must
each yield a counterexample, or the tier-2 Alloy job fails.

**C-FFP-02 is now complete.** `MarketFFP.projected_cost` costs the amortisation,
the wage, the agent fee, the signing bonus, solidarity and training; the commit
gate and the oracle read the same function. Before this level a bonus-only
signing passed the FFP gate and still moved headroom.

## Tier B: the seeded property fuzz

`tools/market_sim/fuzz.gd` drives one seeded corpus of legal propose, agree,
seal, clearance, force, block, loan-obligation and month-tick steps over a
scratch save. The corpus stream is independent of the per-date market RNG, so
the same seed prints the same transcript hash in `every_day` and `fixture_days`
modes. After every step the run calls the Tier A oracle and records the
deferred count; a deferred ID is never reported as a breach. A failure prints
the seed, the step and the minimal replay command, and `--bench` exits `1`
above 120 s.

`tools/check_market_fuzz.py` proves the gate on CI tier 2: same transcript
twice, mode parity, `--plant signed_after_commit` (C-MONEY-02) with a stop-at
replay, and the bench budget. Tier 1 runs `test_market_constraints.gd` only for
oracle edits; the fuzz never enters the merge gate.

### Fast window scope

`tests/test_phase3_seeded_fuzz.gd` runs a seeded five-season world with Full and
Fast leagues: it drives `FastMarketTransfers` checkpoints at each association
window close and checks `C-FAST-01` (markers, active contracts, unique shirts,
Fast-club floors, no Full-club moves and no Full-only rows), annual
`FastDevelopment` at rollovers, queued Full↔Fast round-trips and custom-club
relegation auto-promotion.

### News scope

The `news` oracle scans transfer `interest_event` rows with their deal/war context and the saga copy render. It proves `C-NEWS-01..05`; the seeded fuzz covers `C-NEWS-01..03`, and the five news plants in the corpus (`news_saga_key_split`, `news_unregistered_without_saga_stage`, `news_saga_foreign_move`, `news_render_null_name`, `news_unregistered_shared_dedupe`) prove each predicate is caught.

### Clause scope

The `world` oracle scans stored `market_bid` rows against the release clause
on the contract that covered the bid's opening day. `C-CLAUSE-01` catches a
permanent bid above the clause with no earlier rival at the clause (a raised
bid is exempt); `C-CLAUSE-02` catches a stale `clause_met`. `C-CLAUSE-03`
checks every contract row above the save's `clause_rule_from_rowid` marker:
prohibited associations (`FRA`) never store a clause, mandatory associations
(`ESP`, `POR`, `BRA`) always store one, other associations keep the
deterministic 20% presence roll, and any positive clause is at least the floor
and rounded to the configured step; at the creation checkpoint the stored
clause equals `MarketClauses.price(...)`, which proves the `1.5×–2.0×` band,
the U21 prospect premium (capped at `2.25×`) and the "never below `1.5×`"
clamp. Legacy rows and saves without the marker are exempt. The seeded fuzz
runs one clause war plus a new-rule contract scan covering the
association/prospect branches, and the plants `clause_open_above`,
`clause_met_stale` and `clause_below_floor` prove each predicate is caught.

### Valuation scope

The `world` oracle samples up to 400 players with `player_development` rows and
checks the value split: market value never sits below base value, an eligible
young player with a potential gap is worth more than base value and at most the
configured cap, any other player is worth exactly base value, and weekly wages
anchor to base value. The plants `valuation_potential_ignored` and
`valuation_wage_from_potential` prove the predicate catches an ignored
potential gap and a potential-inflated wage.

### Seller pricing scope

`MarketSellerPricing` prices a sale from the seller's club: listed players
bypass the refusal gate at or below worth, and unlisted players carry the
squad, prospect, star, wealthy-seller and domestic-rival factors. The `deal`
scope checks the stored deal and bid pricing block; the `world` scope samples
sellers across clubs (prospects, top stars, listed players and same-league
rivals) and checks the live evaluation invariants. The seeded fuzz covers one
seller pricing evaluation, and the plants `seller_refusal_breached`,
`seller_protected_discounted` and `rationale_bad_pricing` prove each predicate
is caught.

## Tier C: the Alloy model

`tools/formal/market/model.als` declares every tier-C ID and checks it at a
finite scope: `4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event,
3 Registration, 2 Rollback, 3 ForceStamp, 8 Int`. Each file under `broken/`
removes one fact and must produce a counterexample; the seven variants are named
by the plant corpus maps (`signed_after_commit`, `one_shot_amort`,
`bonus_uncounted`, `wage_skipped`, `arrears_ignored`, `tv_twin`, `permit_voided`).
The model must
also be satisfiable, so a `sanity` run must find an instance.

`tools/formal/alloy_check.py` runs the proof against a pinned Alloy 6.2.0 jar whose
SHA-256 the tier-2 workflow verifies, inside a 10-minute job. The drift gate
`python tools/constraints/check.py --domain market --check --alloy
tools/formal/market/model.als` fails when a tier-C ID is missing, when the
model declares an unknown ID, or when an assert carries no ID. Alloy never
runs during gameplay or on the PR merge gate.

## Where the rules live

- Deals and the commit: [Transfers](transfers).
- The ledger, the measure, the `KIND` to FFP assignment and amortisation:
  [Finances](finances).
- The decision that names the set: [DR-20261129-04](dr-20261129-04).

## For agents

- Registry: `data/market_constraints.json`; mirror: this page.
- Checker: `python tools/constraints/check.py --domain market --check --print-summary`,
  `--plants`, `--alloy tools/formal/market/model.als`, `--oracle <file>`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
