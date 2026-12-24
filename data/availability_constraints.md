# Availability constraints

The availability domain's named invariants: suspensions, injuries, the OUT list,
the season boundary and where a ban is served after a move. This page is the
prose view. The machine view is
`data/availability_constraints.json`, and this file is the wiki page's mirror,
so both move in the same change. The checker
`python tools/constraints/check.py --domain availability --check --print-summary` fails
when an ID is on one side and not the other, when an ID repeats, when an entry
has neither tiers nor a deferral, or when a tier is not A, B or C.

The domain owns the availability facts other domains read. A ban is scoped to
one competition (`C-AVAIL-01`); an injury is body-wide (`C-AVAIL-02`); the
briefing's OUT list is the rows that apply (`C-AVAIL-03`); AUTO and WATCH settle
through one function (`C-AVAIL-04`); and the season boundary is
`C-AVAIL-05`, which cites the rollover order from `C-ROLL-02` rather than
restating it. Every calendar advance heals each open injury by the elapsed days
times its recovery rate, across the season boundary as well (`C-AVAIL-12`), and
its return date always follows the live days left (`C-AVAIL-13`), and one
fixture stores at most one injury row per player, drawn inside its grade from the
fixture seed (`C-AVAIL-14`).

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/availability/` | CI tier 2, never the merge gate |

| ID | Meaning | Tiers |
|----|---------|-------|
| C-AVAIL-01 | A suspension is competition-scoped: it makes the player unavailable only for the competition it names, and only a fixture in that competition serves it. | A, B, C |
| C-AVAIL-02 | An injury is body-wide: an injured player is unavailable in every competition, and no fixture fields an OUT body in the XI, the named bench, or a friendly. | A, B, C |
| C-AVAIL-03 | The OUT list equals the rows that apply: every applicable injury or competition ban appears once, and nothing else is listed. | A, B |
| C-AVAIL-04 | AUTO and WATCH settle the same event set through one settle function, so the same well-formed absence rows result. | A |
| C-AVAIL-05 | After a season boundary, suspension rows survive with their matches left, injury rows survive with their remaining days, and league_discipline is empty. | A, B, C |
| C-AVAIL-06 | Only a domestic league applies the yellow accumulation table: a yellow-total ban is booked in a domestic league, never in a domestic cup, supercup or UEFA competition. | A, B, C |
| C-AVAIL-07 | Every domestic league reads the house yellow cut-offs against its own length: the fifteen-card cut-off is that league's last scheduled matchday, and no earlier cut-off passes it. | A, B, C |
| C-AVAIL-08 | No stranded ban: every pending suspension row names a competition the player's club plays, or is due to lapse at the next boundary; no row survives a boundary that no fixture can serve. | A, B, C |
| C-AVAIL-09 | A ban is served exactly as booked: each booked match decrements once, a re-scope neither duplicates the row nor resets the count, and a competitive forfeit or void decrements pending bans in that competition by one for both sides while a friendly serves none. | A, B, C |
| C-AVAIL-10 | Print matches the pitch: a BAN line names a competition the player is unavailable for, and no fixture (XI, named bench, or friendly) fields an OUT body for that competition or injured. | A, B, C |
| C-AVAIL-11 | An accumulation ban stays in its association; a red or second-yellow ban may cross one. | A, B, C |
| C-AVAIL-12 | Every calendar advance heals each open injury by the elapsed days times its recovery rate, including a tick whose span crosses a season boundary, and deletes a row whose remaining days reach zero in that same tick. | A, B, C |
| C-AVAIL-13 | An injury's live return date is the save date plus its remaining days, and the player is available again once a heal tick reaches that return date. | A, B, C |
| C-AVAIL-14 | At most one injury row is stored per player per fixture, its drawn days sit inside the drawn grade's range, and the same fixture seed and player identity draw the same injury. | A, B, C |

## The house yellow table

Every domestic league in the save shares one table of card counts and ban
lengths: five yellows ban one match, ten ban two, fifteen ban three; a straight
red or a second yellow bans one. What changes per league is the cut-off the
cards must reach. Matchday 19 and matchday 32 stay absolute where the league
runs that long, clamped to the earlier of the stated matchday and the league's
last scheduled matchday. The fifteen-card step has no fixed matchday: its
cut-off **is** that league's last scheduled matchday, so a Championship player
who reaches fifteen on matchday 40 still pays, and a Bundesliga season never
pretends matchday 38 exists.

Cups and Europe keep only the red and second-yellow bans and never threshold on
an ordinary yellow count, so a league tally never empties a cup XI and a cup
tally never feeds the league table (`C-AVAIL-06`). The league length is read
from the competition's own `matchdays`, so the cut-offs follow each league's
real size rather than a Premier League constant (`C-AVAIL-07`).


## The silent drift this domain fixes

Ban and injury rules live in `SeasonAvailability` and both settle paths. The
wiki tables and the dual settle can drift, so the player sees a wrong OUT list
or a ban that never serves. The oracle recomputes the visible set from the raw
`league_absence` rows and compares it with `SeasonAvailability.unavailable` and
`SeasonAvailability.absences`; the boundary scope reads the committed tables
after `SeasonArchive.clear_live`.

The named exceptions are not breaches. A suspension names exactly one
competition, so it never empties another competition's XI. An injury has no
competition of its own, so it empties every XI. The boundary keeps suspension
rows (with their `matches_left`) and open injury rows (with their `days_left`)
and removes every `league_discipline` row.

## Plant corpus

`data/availability_plants.json` names every known-defect plant once: `name`, its
expected `C-*` id, the `scope`, `sql` bound to the club, typed `overrides` and,
for the tier-C plants, an `alloy.broken` stem under
`tools/formal/availability/broken/`. A plant flagged `miss` is the must-miss
control: its SQL touches no checked value, so it must never report its id.

## Where the rules live

- What a ban costs and how long: [Suspensions](suspensions).
- Bodies out by injury: [Injuries](injuries).
- What survives the boundary: [Multi-season](multi-season).
- The season loop that fields the XI: [Season](season).

## For agents

- Registry: `data/availability_constraints.json`; mirror: this page.
- Checker: `python tools/constraints/check.py --domain availability --check
  --print-summary`, `--plants`, `--alloy tools/formal/availability/model.als`,
  `--oracle scripts/sim/league/availability_constraints.gd`.
- Domain id `availability`; family token `AVAIL`. Owns the eleven `C-AVAIL-*`;
  cites `C-ROLL-02` for the boundary order. The settle and rollover dispatch
  hook lands with the shared hook in #676.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
