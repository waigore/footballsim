# Friendlies constraints

Pre-season friendly rules and their named invariants. The machine view is
`data/friendlies_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

Friendly fixtures are season-owned rows on the shared calendar with competition
kind `friendly`. They never touch the league table, cup-tied records, season
player stats, or discipline. Injuries stay body-scoped so they can carry into
the competitive season. Hosted cups borrow the Audi Cup, classic Emirates Cup,
and International Champions Cup shapes; one hosted cup runs per active
top-flight nation, plus exactly one tour cup of each style.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-FRIEND-01 | No club is scheduled for two pre-season friendly fixtures on the same date. | A, B |
| C-FRIEND-02 | Every Full-detail club whose opening league has a pre-season window plays between three and five pre-season friendly ties, targeting four, and friendly cup ties count toward that band; a club with fewer than three free dates in its window plays on every free date; a mid-season Full club plays zero friendlies in that season and enters the band when its cycle rolls over. A supply-only club from a Fast-detail or inactive league has no minimum and plays at most four pre-season friendly ties (one-offs plus cup games). | A, B |
| C-FRIEND-03 | Friendly results never write league table rows, cup-tied appearances, or season player-stats ledger rows. | A, B |
| C-FRIEND-04 | Friendly cards write no discipline row and no suspension, suspensions are not served in friendlies, and injuries stay body-scoped so they may carry into the season. | A, B |
| C-FRIEND-05 | Hosted friendly cups keep their borrowed shape: Audi-style knockout has four clubs with semi-finals then a final and third place, 90 minutes then penalties; Emirates-style mini-table has four clubs playing two games each over two days; ICC-style tour has six to eight clubs on at least two neutral venues playing three games each, 90 minutes then penalties. Every hosted cup is hosted by a Full-detail top-flight club whose league is opening, and every tour cup with a host uses a Full-detail top-flight host. | A, B |
| C-FRIEND-06 | One-off friendlies are played at a neutral venue and pair clubs only when their pre-season windows overlap; they prefer cross-nation opponents when a legal overlapping opponent exists, and a multi-nation save pairs at least one cross-nation one-off only when at least two active opening nations have overlapping pre-season dates; single-nation or non-overlapping-nation saves never force a cross-nation one-off. | A, B |
| C-FRIEND-07 | No friendly fixture is scheduled on a domestic supercup date, before the save epoch E, outside [max(E, mw1(club) - 21), mw1(club) - 1] for either participating club, or on or after matchweek one for either participating club. | A, B |
| C-FRIEND-08 | Every active top-flight nation whose top-flight league is opening in the current cycle installs at least one hosted friendly cup inside that nation's own top-flight pre-season window; a mid-season top-flight nation installs it when its cycle rolls over; exactly one tour cup of each borrowed style runs when the tour cycle is opening, inviting only overlapping-window clubs. Every invited cup guest is a non-stub club from an opening league whose window contains all cup dates and is free on all cup dates; guests are chosen by tier proximity (top flight first, then closest tier), distinct nation (the host's nation counts as already chosen), freshness and deterministic seeded order; no guest is from a mid-season league and no guest exceeds its club tie cap. | A, B |
| C-FRIEND-09 | Every friendly participant's league is listed in `save_meta.friendly_windows` and the fixture date lies inside that league's recorded window; no club whose league is mid-season plays any friendly in any season (one-off, hosted cup or tour). | A, B |
| C-FRIEND-10 | A scoped cycle rollover re-mints pre-season friendlies and hosted cups only for the rolling cycle (and re-mints the tour cups only when the tour cycle rolls) without modifying any fixture in another cycle. | A, B |
| C-FRIEND-11 | After catch-up and friendly minting, the save clock equals the earliest kickoff of any remaining unplayed fixture on or after the save epoch E, or E when none remains, and no unplayed fixture has a kickoff before the clock. | A, B |
| C-FRIEND-13 | Cup guest quality: for every hosted or tour cup, if at least `needed` distinct-nation top-flight clubs in opening leagues have windows covering all cup dates (excluding the host's nation when there is a host), the invited guests are top-flight with distinct nations; when top-flight clubs are not enough, no invited guest has a worse tier than the closest available tier needed to fill the field; no nation repeats while an eligible unchosen nation exists. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain friendlies --check --print-summary
python tools/constraints/check.py --domain friendlies --plants --print-summary
python tools/constraints/check.py --domain friendlies --oracle scripts/sim/league/friendlies_constraints.gd
```

## For agents

- Registry: `data/friendlies_constraints.json`; mirror: this page.
- Tier A: `FriendliesConstraints.scan("friendlies")` over the save.
- Tier B: `tests/test_friendlies_constraints.gd` and `tests/test_friendlies_fuzz.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
