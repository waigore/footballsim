# Lineup constraints

The lineup's named invariants: what the strongest XI must always hold true when
it is composed from a squad, a competition and the day's availability. This page
is the prose view. The machine view is `data/lineup_constraints.json`, and this
file is the wiki page's mirror, so both move in the same change. The checker
`python tools/constraints/check.py --check --print-summary` fails when an
ID is on one side and not the other, when an ID repeats, when an entry has
neither tiers nor a deferral, or when a tier is not A, B or C.

The lineup does not own eligibility or availability. It cites the facts another
domain owns and must not restate them:

| Cited id | Owner | What it says |
|----------|-------|--------------|
| C-ELIG-01, C-ELIG-07, C-ELIG-08 | market | who is selectable for a competition (registration, list, cup-tied) |
| C-AVAIL-01, C-AVAIL-02, C-AVAIL-03 | availability | competition-scoped bans, body-wide injuries, the OUT list |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/lineup/` | CI tier 2, never the merge gate |

| ID | Meaning | Tiers |
|----|---------|-------|
| C-LINEUP-01 | The XI never holds a player ineligible for that competition (registration, list or cup-tied), with no exception. | A, B, C |
| C-LINEUP-02 | The XI holds no unavailable player, with no exception: neither an injured (body-wide) nor a suspended (competition-scoped) body is ever fielded to reach eleven. | A, B, C |
| C-LINEUP-03 | Exactly one keeper when a keeper is eligible and available; with none, slot 1 holds the highest-`def` fit outfielder (ties `phy`, `overall`, shirt number) for any kicked-off XI of seven to eleven. | A, B, C |
| C-LINEUP-04 | The XI saved against the competition is the XI both outcome paths field, keeper slot included; the stand-in saved is the body the watched engine puts in goal. | A, B, C |
| C-LINEUP-05 | The floor counts eligible fit bodies: one to six never kicks off (forfeit 0-3, or 0-0 void when both are short), scoped to kicked-off fixtures. | A, B, C |
| C-LINEUP-08 | The shape a side fields is one of the closed catalogue's twelve ids, and so is every property a manager may name; an unknown label is never fielded as a shape. | A, B, C |
| C-LINEUP-06 | A shirt is scored overall plus twelve for an exact job and five for one in the same family; slots 1..N fill best-first in the published order with slot 1 keeper or stand-in first, and a short XI keeps unique shirts 1..N with trailing slots empty. | A, B, C |
| C-LINEUP-07 | No two active players share a shirt or a base: at kick-off (and on the briefing) every starter stands in his own shirt's slot of the live formation, a short XI fills shirts 1..N contiguously with the keeper in shirt 1 and trailing slots empty, a mid-match shape change reseats the active players into contiguous slots 1..N of the new shape, and shirts survive substitutions, stand-in keepers and snapshots. | A, B, C |
| C-LINEUP-09 | The preferred shape survives matchday selection unless the best alternative clears the stubbornness bar, and equality keeps the preferred. | A, B, C |
| C-LINEUP-10 | The chosen shape and XI are a pure function of the profile and the day's pool: the same squad gives the same shape and the same eleven. | A, B, C |
| C-LINEUP-11 | The shape the briefing shows, the shape the head-up display shows and the shape the engine fields are one value per fixture. | A, B |
| C-LINEUP-12 | Turkey's matchday foreign law holds: 1. Lig league play and, in Season 1, a 1. Lig club's Türkiye Kupası tie keep at most six foreigners on the pitch at once, checked on the starting eleven and at every live substitution, relaxing only when enforcing the cap would leave fewer than seven eligible fit players and only by the smallest amount needed; the Süper Lig has no on-pitch foreign cap and the cup has none from Season 2. In Season 1 the cup keeps contracted seniors who are domestic-unlisted or over the foreign or senior-foreign cap eligible while pending and other ineligible rows and cup-tied players stay barred; from Season 2 each club reads its own tier's A-list in the cup. | A |
| C-LINEUP-13 | The non-EU matchday laws hold: in Super League 1, Super League 2, the Greek Football Cup and the Greek Super Cup a Greek club's eleven plus named bench holds at most five non-EU players (EU and EEA nationals exempt); in the Chance Liga, the Chance Národní Liga and the MOL Cup (FAČR) a Czech club's eleven holds at most five non-EU players and every live substitution keeps at most five on the pitch; the cap relaxes only when enforcing it would leave fewer than seven eligible fit players and only by the smallest amount needed. | A |

## The defect this domain fixes

`scripts/sim/league/strongest_xi.gd` used to refill the XI from one bucket that
held availability and eligibility together. When fewer than eleven players were
fit, a cup-tied or unlisted player could take a slot that `C-ELIG-08` says he
must not. The pick now excludes every ineligible player before any refill, and
availability is strict: no injured or suspended body is ever fielded to reach
eleven. A side with seven to ten fit bodies kicks off short with an empty bench,
slot 1 filled first by the best fit keeper or the highest-`def` stand-in, and
every fit body holding a unique shirt in `1..N`.

`C-LINEUP-12` reads `TurkeyLineupLaw` on its own: it counts Turkey's foreigners
from the club's player rows, allows a 1. Lig eleven six foreigners beyond the
seven-player relaxation, and recomputes the Season 1 cup exemption and the
Season 2 tier A-list from the registration table. The engine filters live
substitutions through the same on-pitch cap.

`C-LINEUP-13` reads `LineupSheetCap` on its own: it takes the competition's
matchday non-EU cap from the market rules, counts the eleven's non-EU players
from their nationality, and allows five beyond the seven-player relaxation.
Turkey stays under `C-LINEUP-12`. Greece's named bench and live substitutions
read the same remaining allowance from the fixture bench rules; Czechia leaves
the named bench uncapped and keeps at most five non-EU players on the pitch at
every live substitution.

## Tier B calibration census

`tests/test_lineup_constraints.gd` measures `C-LINEUP-09` on the shipped seed:
for every club with a distinct catalogue second shape, it removes each
preferred-XI starter in turn and records whether the pick leaves the preferred
shape. Bucketing the clubs at the shipped stubbornness boundaries (bottom
`<= 0.35`, top `>= 0.55`) shows the flexible quartile switches more than the
middle band and the middle more than the stubborn one, the top quartile switches
in no more than 10% of sampled fixtures, and the bottom leads the top by at least
10 percentage points. The absolute 50%/10% target and the whole-family-out case
are deferred to a follow-up calibration issue, not gated here.

## Plant corpus

`data/lineup_plants.json` names every known-defect plant once: `name`,
`expected` `C-*` ids, `scope`, `sql` and typed `overrides`. A plant flagged
`miss` is the must-miss control: its SQL touches no checked column, so it must
never report its id. `--plants` fails when a plant id is absent from the
registry, a scope is unknown, or the corpus holds no control.

## Where the rules live

- Who is selectable: [Registration and associations](registration).
- What a ban costs and how long: [Suspensions](suspensions).
- Bodies out by injury: [Injuries](injuries).
- The season loop that fields the XI: [Season](season).

## For agents

- Registry: `data/lineup_constraints.json`; mirror: this page.
- Checker: `python tools/constraints/check.py --check --print-summary`,
  `--plants`, `--alloy tools/formal/lineup/model.als`, `--oracle
  scripts/sim/league/lineup_constraints.gd`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
