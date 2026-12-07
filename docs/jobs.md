# Managerial jobs

The job market is a simulation package beside the player market. The wiki
`Simulation rules` page owns the prose; this note is the repo-side map.

## Seat

Every club in an active save competition has one `club_seat`: `seated` with one
permanent manager, or `vacant` with exactly one caretaker. A dugout is never
empty. The manager is a first-class save entity with an opaque `manager_id`;
persona, levers, mentality and the preferred/second shape belong to the
manager, not the club. The bootstrap freezes today's effective profile onto
each minted manager so season one is bit-identical.

## Exits and search

Performance and board patience settle on matchday with a honeymoon window.
Mutual consent and rare resignation are possible; the end-of-season review,
contract expiry and retirement run inside the `jobs_review` rollover step.
Retirement rises softly from 58 and sharply from 65, with no comebacks.

Vacant clubs search each day. Desperation rises with vacant days and widens the
reputation band; same-association is preferred. A caretaker is promoted once
the interim record clears the bar over a minimum sample. A poach pays
compensation; a sack pays severance. Both post through `MarketFinance` under
the `management` ledger kind. God has three verbs: `SACK`, `APPOINT`, `BLOCK`.

## Career ledger

Every competitive fixture accrues W/D/L, goals and 3/1/0 points to the manager
stamped on that fixture for that club. Forfeits count as awarded; a 0–0 double
void accrues nothing. Trophies post at the rollover to the seated man. The
spell table keeps one row per stint; the career totals and trophy map live on
the manager.

## Surface

The season rail gains `JOBS` beside `TRANSFERS`. Bands: vacancies, shortlists,
rumours, moves, contracts, unemployed, open feed. The inspector shows state,
reason, terms and timeline; each row deep-links to a club or manager page. The
encyclopedia manager page follows the person, shows career and spell blocks,
and the club page shows the seat or `VACANT · CARETAKER`.

## Verification

Registry `data/jobs_constraints.json`, oracle
`scripts/sim/jobs/jobs_constraints.gd`, checker
`tools/constraints/check_jobs_constraints.py`. Predicates are cited by `ConstraintOracles`
on settle and rollover. Alloy tier-C predicates are not declared yet.
