# Match report constraints

The AUTO match report's named invariants: what a synthetic report must always
hold true once it is written from a scoreline, a seed and a selection. This page
is the prose view. The machine view is
`data/match_report_constraints.json`, and this file mirrors the wiki page, so
both move in the same change. The checker
`python tools/check_match_report_constraints.py --check --print-summary` fails
when an ID is on one side and not the other, when an ID repeats, when an entry
has neither tiers nor a deferral, or when a tier is not A, B or C.

The report owns how a synthetic event set is drawn. Its goal clips follow that
event set, so the clips share this domain. The report does not own the scoreline,
the selection or the availability outcome; those stay with the season loop, the
lineup and availability domains.

## The predicates

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/match_report/` | CI tier 2, never the merge gate |

| ID | Meaning | Tiers |
|----|---------|-------|
| C-MATCH-01 | A penalty goal carries no assist. | A, B |
| C-MATCH-02 | An assist is never the scorer of the same goal. | A, B |
| C-MATCH-03 | Every event names a player from that side's selection. | A, B |
| C-MATCH-04 | Every event minute sits in the legal window: 1 to 90, or 1 to 120 when the tie played extra time, and a minute after 90 belongs only to a goal or its assist. | A, B |
| C-MATCH-05 | Extra-time goals are stamped after 90, regulation goals stay within 90, and the goal events number the leg score including extra time. | B |
| C-MATCH-06 | The same seed rebuilds the same report, including penalty tags. | B |
| C-MATCH-07 | A player has at most one exit minute; a red and an injury on one player share the earlier minute and both survive. | A, B |
| C-MATCH-08 | No goal, assist or booking names a player at or after their exit minute. | A, B |
| C-MATCH-09 | A second yellow in one match is a red send-off: no second-yellow red lacks an earlier booking, and a flagged second-yellow red removes the player at its own minute. | A, B, C |
| C-MATCH-10 | A report carries at most one yellow per player; a second booking is folded into the red. | A, B, C |
| C-MATCH-11 | A played fixture carries one goal clip per goal event on its report. | A, B |
| C-MATCH-12 | A played fixture's clip count equals its saved score, home goals plus away goals. | A, B |
| C-MATCH-13 | The clips list in minute order and the running score on the last clip is the saved score. | A, B |
| C-MATCH-14 | A played fixture's goal-event count equals its saved score on each side. | A, B |
| C-MATCH-15 | Every played play-off, play-out or relegation tie leg writes match-event rows, player lines and absences, like any other AUTO fixture. | A, B |
| C-MATCH-16 | The tie winner still matches the score, extra time and penalties rule; the report never changes it. | A, B |
| C-MATCH-17 | Every frame of a stored goal-clip pack carries an on-pitch official, and the replay places that official instead of a viewer-side offset. | A |

## The defects this domain fixes

- **Score-only ties.** Play-off and relegation ties used to sample a score and
  write nothing else. They now write a full AUTO report through `TieReports`,
  so those legs carry goals, assists, cards, injuries, player lines and
  absences like a league or cup fixture. Extra-time goals land after 90 and the
  tie's winner is still the sampled one.
- **Extra time in AUTO legs.** A cup or continental knockout leg that went past
  90 used to stamp every event inside regulation. `LeagueCupTie.simulate` now
  returns the extra-time goals per side, and `MatchEvents.side` draws those
  goals on 91 to 120. Regulation goals stay on 1 to 90 and the report's goal
  count still matches the leg score including extra time.
- **A red and an injury on one player.** The exit collapse used to keep the
  earlier row and discard the later outcome, losing either the ban or the
  injury. Both rows now survive at the player's earliest exit minute, so
  settlement applies both.
- **Two yellows with no send-off.** The card draw was one flat loop that only
  blocked the same minute and player twice. A player could be booked at 59' and
  again at 63' with no red and stay on for later goals. The draw now keeps one
  booking per player and turns the next into a red marked `second_yellow`, at a
  later minute, and removes the player for the rest of the report. The flag is
  stored in `match_event.second_yellow` so the oracle can check it.
- **Goal clips short of the scoreline.** `LeagueHighlights.store_auto` walked the
  goal events and incremented a running score from those rows alone. When the
  event list fell short of the saved score, the clips were short too, and nothing
  caught it. The clips now share the report's domain: each played fixture gets
  one clip per goal event, the clip count matches the saved score, the clips list
  in minute order and the running score on the last clip is the saved score.
- **A replay official who stood in the wrong place.** Packs dropped the official
  the snapshots carried and the viewer lerped him to a guessed point beside the
  ball, so report clips showed an official who was nowhere near the match one.
  Every frame now stores his pitch position and the replay places him from the
  frame; a pack written before the field existed is redrawn on open, never
  replayed on the guess.
- **A score the report cannot attribute.** A goal was dropped when the picker
  found nobody left on the pitch, so the saved score could hold a goal the
  report never named. `MatchEvents.side` now draws the goal at a minute when a
  chosen player was still on, and `LeagueSeasonSim` reduces the saved score to
  the goal events it wrote. The oracle checks every played fixture's goal-event
  count against its saved score.

## Plants and dispatch

`data/match_report_plants.json` names every known-defect plant once: `name`,
`expected` `C-*` ids, `scope` and `sql`. A plant flagged `miss` is the must-miss
control: its SQL touches no checked row, so it must never report its id.

The runtime oracle exposes `MatchReportConstraints.scan("report")` and an inert
`after_report()` gated by `audit_enabled`, plus `scan("clips")` and an inert
`after_clips(fixture_id)`. `MatchReportClips` holds the clip checks, including
C-MATCH-17's pass over every stored pack frame. The seeded
fuzz lives in `tests/test_match_report_fuzz.gd`; the tier-1
`match-report-constraints-lint` job runs the registry, plant and oracle checks.
The tier-C Alloy model at `tools/formal/match_report/` proves the send-off
predicates; its broken variants produce a counterexample on CI tier 2.

## Where the rules live

- The report builder: `scripts/sim/league/match_events.gd`.
- The cup and continental legs that add extra time: `LeagueCupTie.simulate`.
- The season loop that records the report: `LeagueSeasonSim`.
- The report store: `scripts/data/league_report.gd`.
- The AUTO report outcome rules: [Season](season), [Domestic cups and supercups](domestic-cups),
  [UEFA club competitions](uefa), [Open play](open-play), [Suspensions](suspensions).

## For agents

- Registry: `data/match_report_constraints.json`; mirror: this page.
- Checker: `python tools/check_match_report_constraints.py --check
  --print-summary`, `--plants`, `--oracle
  scripts/sim/league/match_report_constraints.gd`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
