# UEFA access constraints

The live European ranking invariants: which association earns how many places,
how the league phase composes to 36, how pots and tiebreaks follow the
coefficient, and how the seeded priors reproduce the shipped shape. This page is
the prose view; the machine view is `data/uefa_access_constraints.json`, and this
file mirrors the wiki page, so both move in the same change. The checker
`python tools/constraints/check.py --check --print-summary` fails
when an ID is on one side and not the other, when an ID repeats, when an entry
has neither tiers nor a deferral, or when a tier is not A, B or C.

The domain reads the coefficient ledger, the access binding, the league-phase
composition and the pots; it does not own the writers. It cites
`C-GEOM-02` (one live European entry per club) from Season geometry.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-UEFA-01 | Base place counts match the rank table for the effective ranking: an association's bound places per round equal the bundle of the rank it holds. | A, B, C |
| C-UEFA-02 | Exactly two European Performance Spots each season, awarded to the two associations with the best single-season coefficient of the previous season. | A, B, C |
| C-UEFA-03 | Champions League and Europa League title holders enter the UCL league phase; a vacancy preserves exactly 36 league-phase clubs and even ties. | A, B, C |
| C-UEFA-04 | Pots are monotonic in max(club five-season total, 0.20 x association five-season total); the UCL title holder is pot-one seed one. | A, B, C |
| C-UEFA-05 | An association's season coefficient is the sum of its clubs' season points divided by the distinct clubs it entered, with no double count. | A, B |
| C-UEFA-06 | The base access list lags two seasons (N to N+2) and EPS and title holders lag one (N to N+1); a reload reproduces the same ledger, binding and draw. | A, B |
| C-UEFA-07 | Every qualifying round's field is even and each league phase composes to exactly 1 UCL TH + 1 UEL TH + 2 EPS + rank places + qualifying winners = 36. | A, B, C |
| C-UEFA-08 | No active association exceeds its seeded stub reserve: a gained place always resolves to an authored club, and no club is minted at runtime. | A, C |
| C-UEFA-09 | The seeded priors, run through the rank table, reproduce the shipped 2026/27 season-one shape exactly, including the Belgian rank-8 bundle. | A, B, C |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/uefa_access/` | CI tier 2, never the merge gate |

## The defect this domain fixes

The old league phase collected every alive club plus every `cup_tie` winner and
sliced the list to 36. That looked like a 36-club phase but the seeded UCL shape
actually resolved to 37 (29 direct + 5 champions-path play-off + 3 league-path
play-off), so one club was silently dropped. `C-UEFA-07` makes the 36 a
composition — direct places, feeder winners and drop-ins — so a short or long
field is a reported defect, never absorbed by a slice.

The frozen access list had the same shape problem: four associations' places were
hardcoded and the rest never moved. `C-UEFA-01` binds places to the rank table,
so an association that climbs inherits the bundle of the rank it reaches and one
that falls releases it.

## Where the rules live

- Live access, lags, EPS, title holders, pots, tiebreak: [UEFA club competitions](uefa).
- The rollover that settles the ledger: [Multi-season](multi-season).
- One live entry per club: [Season geometry constraints](season-geometry-constraints).

## For agents

- Registry: `data/uefa_access_constraints.json`; mirror: this page.
- Checker: `python tools/constraints/check.py --check`, `--plants`,
  `--alloy tools/formal/uefa_access/model.als`, `--oracle
  scripts/sim/league/uefa_access_constraints.gd`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
| C-UEFA-10 | Projecting with final standings, final cup winners and empty overrides reproduces the exact (club to competition, round, kind) mapping of `LeagueEuropeEntries.regenerate` across every active shipped UEFA association. | A |
| C-UEFA-11 | Calling `describe` or `project` performs zero writes to SQLite, `LeagueSave` or `SeasonArchive`. | A |
| C-UEFA-12 | Every five-season association and club coefficient read sums five consecutive completed seasons save-wide: [season_index - 5, season_index - 1] before season_index settles, [season_index - 4, season_index] once settled or for a prior season, never four seasons. | A, B |
| C-UEFA-13 | Seeded five-season club priors order the strongest entry stage first, stay at or below 0.90 x their association's five-season total without double-dividing by five, place direct UCL and UEL entrants above the 0.20 x association floor with distinct totals, and leave weaker entrants and reserve stubs below the floor so it acts selectively. | A, B |
| C-UEFA-14 | In every v29+ world save from Season 2 onward, all 19 shipped UEFA associations derive their entries from real archived league tables and real cup winners: the carried list holds no shipped association and no shipped association's entry carries a CARRIED OVER or STUB SLOT fallback source, while unshipped associations stay inside their seeded stub reserves (C-UEFA-08). | A, B, C |
