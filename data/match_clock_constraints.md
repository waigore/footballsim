# Match clock constraints

The clock's named invariants around the end of a period. The machine view is
`data/match_clock_constraints.json`; this page mirrors the wiki page of the
same name, so both move in the same change.

A period's limit is a floor, not a wall: when a penalty is awarded in that
period it is taken before the whistle, with the clock reading past the limit
and the added-time board unchanged. After the kick the period ends at the first
of the ball stopping, the ball going out of play, or any player other than the
defending goalkeeper playing it — there is no rebound follow-up — and a goal
from the kick ends the period with no kick-off. A taker may not play the ball
twice before another player has touched it. Only penalties extend a period;
every other pending restart still ends it as before.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-CLOCK-01 | A period never ends while a penalty awarded in it is pending: the whistle waits for the kick, and every awarded penalty produces a penalty_taken event in that period. | A, B, C |
| C-CLOCK-02 | An extended period's end clock is at or after its limit, and the extension never changes the added-time board that was posted when the penalty was awarded. | A, B, C |
| C-CLOCK-03 | After an end-of-period penalty is taken the period ends at the first of the ball stopping, the ball going out of play, or any player other than the defending goalkeeper playing the ball; a goal from that kick ends the period with no kick-off. | A, B, C |
| C-CLOCK-04 | No goal is credited to a penalty taker from his own second touch before another player has touched the ball. | A, B, C |

## Checker

```bash
python tools/constraints/check_match_clock_constraints.py --check --print-summary
python tools/constraints/check_match_clock_constraints.py --plants --print-summary
python tools/constraints/check_match_clock_constraints.py --oracle scripts/sim/match_engine/match_clock_constraints.gd
python tools/constraints/check_match_clock_constraints.py --alloy tools/formal/match_clock/model.als
```

Tier A is `MatchClockConstraints.audit(scope, engine)`, dispatched from the
period-penalty path and enabled only in tests. Tier B is
`tests/test_match_clock_fuzz.gd`. Tier C is `tools/formal/match_clock/`; the
broken variants each end a period on a pending penalty or let a second touch
score.

The engine keeps the rule in `match_engine_period_penalty.gd`: the clock's
`_tick_clock_end` holds the period open while a penalty is pending or live, and
the end-of-period kick resolves on the strict Law 14 completion rule. The live
mid-game penalty keeps its ordinary play once taken.

Do not carry IDs in `.gd` comments; the registry is the machine view.
