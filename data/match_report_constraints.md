# Match report constraints

The AUTO match report's named invariants: what a synthetic report must always
hold true once it is written from a scoreline, a seed and a selection. This page
is the prose view. The machine view is
`data/match_report_constraints.json`, and this file mirrors the wiki page, so
both move in the same change. The checker
`python tools/constraints/check.py --check --print-summary` fails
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
| C-MATCH-03 | Every event names a player from that side's selection, except an own-goal row, which names a player from the other side. | A, B |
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
| C-MATCH-14 | A played fixture's goal-event count equals its saved score on each side, except a summary-only fixture (`summary_only = 1`) admitted by C-MATCH-29, which is exempt and carries zero `match_event` rows. | A played fixture's goal-event count equals its saved score on each side, except a summary-only pre-start fixture (`summary_only = 1`), which is exempt and carries zero `match_event` rows. |
| C-MATCH-15 | Every played play-off, play-out or relegation tie leg writes match-event rows, player lines and absences, like any other AUTO fixture. | A, B |
| C-MATCH-16 | The tie winner still matches the score, extra time and penalties rule; the report never changes it. | A, B |
| C-MATCH-17 | A pack's goal frame credits the report's scorer: the frame the engine block names shows the goal (g = 1) and the block's scorer key equals the report scorer. | A, B |
| C-MATCH-18 | A pack's engine block equals the report row: same scorer, same assist when tagged, same own-goal flag, no assist on a penalty row, no own goal on a penalty row, the assist is never the scorer, and the block's minute equals the row's. | A, B |
| C-MATCH-19 | A pack's last frame carries score_after, and every frame before the goal frame carries the score before it. | A, B |
| C-MATCH-20 | Every version 2 frame carries the referee's position and facing. On-pitch means 3 <= x <= L-3 and 3 <= y <= W-3, the bounds the engine clamps to. A version 1 frame carries no referee field. | A, B |
| C-MATCH-21 | The goal frame's clock reads the report's minute: ceil(clock / 60) equals the report minute. | A, B |
| C-MATCH-22 | The same seed, XI and report row rebuild a byte-identical pack after GoalHighlight.pack; a changed seed changes it. | B |
| C-MATCH-23 | The auto draw path builds packs through `GoalClipBuild`, and no goal_vignette module exists in the tree. | A |
| C-MATCH-24 | A pack's frame times start at 0, increase, sample at 12 fps, and keep at least one frame after the goal frame. | A, B |
| C-MATCH-25 | Over the pre-goal frames of a drawn pack, at least ceil(0.68n) bodies travel two metres, at least ceil(0.55n) show a step of 0.08 metres, and at least ceil(0.36n) still step in the last second, where n is the body count. | A, B |
| C-MATCH-26 | Every drawn pack reaches its goal before the pack ends, with the goal frame crediting the report's scorer and the assist the request carries. | A, B |
| C-MATCH-27 | An own-goal tag rides a goal row credited to the side that gained it, names a defender on the conceding side, is never also a penalty, any assist on it belongs to the benefiting side, and the same seed rebuilds the same tag. | A, B, C |
| C-MATCH-28 | The persisted own-goal row is kind='goal', own_goal=1 and penalty=0, names a player from the other side, sits under the benefiting club, is not counted in the defender's league_player_stat.goals, and any assist row shares the fixture, minute and club and is a different player. The defender's goals tally excludes summary_goals attributed by summary-only fixtures admitted by C-MATCH-29 while remaining strict for all event-backed goals. | The persisted own-goal row is kind='goal', own_goal=1 and penalty=0, names a player from the other side, sits under the benefiting club, is not counted in the defender's league_player_stat.goals, and any assist row shares the fixture, minute and club and is a different player. The defender's goals tally excludes summary_goals attributed by summary-only fixtures while remaining strict for all event-backed goals. |
| C-MATCH-29 | A played fixture with `summary_only = 1` has zero `match_event` rows and zero `goal_highlight` rows, and is valid only when it kicks off before `save_meta.opening_date` or belongs to a `detail = 'fast'` competition without an auto-Full override (the fixture is unflagged `watched = 0` and neither club is followed in `league_interest`); such a fixture is the only kind exempt from event parity, and every other played fixture enforces full event parity. | A played fixture with `summary_only = 1` has `kickoff < save_meta.opening_date`, zero `match_event` rows and zero `goal_highlight` rows, and is the only kind of played fixture exempt from event parity; every other played fixture enforces full event parity. |

### Goal-clip terms

- **on-pitch**: `3 <= x <= L-3` and `3 <= y <= W-3`, the same bounds
  `_update_referee` clamps to.
- **reads the minute**: `ceil(clock / 60) == report minute`.
- **same pack**: byte equality after `GoalHighlight.pack`, not frame equality;
  compression is deterministic in Godot, so the byte compare is the stricter
  claim. The invariant is over `(seed, XI, report row)`, because the XI depends
  on availability, ineligibility and lineup state at draw time.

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
- **A score the report cannot attribute.** A goal was dropped when the picker
  found nobody left on the pitch, so the saved score could hold a goal the
  report never named. `MatchEvents.side` now draws the goal at a minute when a
  chosen player was still on, and `LeagueSeasonSim` reduces the saved score to
  the goal events it wrote. The oracle checks every played fixture's goal-event
  count against its saved score.
- **An own goal nobody watched.** A synthetic report could draw goals and
  penalties only, so an auto fixture could never mark an own goal the way a
  watched night can. `MatchEvents.promote_own_goals` now tags a share of the
  drawn goals at the watched engine's own rate: the row is a goal for the side
  that gained it, the tagged man is a defender on the conceding side (keeper
  included), the tag never rides a penalty, and any assist is an attacker on
  the benefiting side. The tag is seeded per fixture, so the same seed rebuilds
  the same mark, and it never moves the scoreline. The flag is stored in
  `match_event.own_goal` and `goal_highlight.own_goal`.
- **A watched own goal that lost its mark.** The live engine named the defender
  with an `Own goal —` prefix, gave him no helper, and turned a defending
  keeper's last touch into a corner. Now the last touch decides: a ball between
  the posts and under the bar is one goal, an own goal exactly when the last
  touch is a defending player (keeper included), and the benefiting side's last
  touch inside the same sixteen-second window is the helper. A direct penalty
  goal is the taker's and marked `(PEN)`; a held and carried penalty is an own
  goal with no penalty mark. The engine writes the plain name and sets the flag,
  so the goal sheet, stored row, clip, HUD and roundup show one form, and the
  defender's match row reads `1 OWN GOAL`. A stored watched own goal is still
  `kind='goal'` plus `own_goal=1`, under the benefiting club, out of the
  defender's goals tally, with its assist row on the same fixture, minute and
  club (`C-MATCH-28`).

## Plants and dispatch

`data/match_report_plants.json` names every known-defect plant once: `name`,
`expected` `C-*` ids, `scope` and `sql`. A plant flagged `miss` is the must-miss
control: its SQL touches no checked row, so it must never report its id.

The runtime oracle exposes `MatchReportConstraints.scan("report")` and an inert
`after_report()` gated by `audit_enabled`, plus `scan("clips")` and an inert
`after_clips(fixture_id)`. `MatchReportClips` holds the clip checks. The seeded
fuzz lives in `tests/test_match_report_constraints.gd`; the tier-1
`match-report-constraints-lint` job runs the registry, plant and oracle checks.
The tier-C Alloy model at `tools/formal/match_report/` proves the send-off
predicates; its broken variants produce a counterexample on CI tier 2.

## Where the rules live

- The report builder: `scripts/sim/league/match_events.gd` (the draw lives in
  `match_event_draw.gd`, the own-goal pass in `match_event_own_goals.gd`).
- The cup and continental legs that add extra time: `LeagueCupTie.simulate`.
- The season loop that records the report: `LeagueSeasonSim`.
- The report store: `scripts/data/league_report.gd`.
- The AUTO report outcome rules: [Season](season), [Domestic cups and supercups](domestic-cups),
  [UEFA club competitions](uefa), [Open play](open-play), [Suspensions](suspensions).

## For agents

- Registry: `data/match_report_constraints.json`; mirror: this page.
- Checker: `python tools/constraints/check.py --check
  --print-summary`, `--plants`, `--oracle
  scripts/sim/league/match_report_constraints.gd`.
- Do not carry IDs in `.gd` comments; the comment ban forbids it. The registry is
  the machine view.
