# Match clock constraints

The clock's named invariants around the end of a period live in
`data/match_clock_constraints.json`; the prose mirror is
`data/match_clock_constraints.md`. This page is the short domain guide.

A period's limit is a floor, not a wall. When a penalty is awarded in a period
it is taken before the whistle, with the clock reading past the limit and the
posted added-time board unchanged. After the kick the period ends at the first
of the ball stopping, the ball going out of play, or any player other than the
defending goalkeeper playing it — there is no rebound follow-up. A goal from the
kick ends the period with no kick-off. A taker may not play the ball twice
before another player touches it. Only penalties extend a period; every other
pending restart (throw-in, corner, free kick, goal kick) still ends it as
before. Mid-game penalties keep live play once taken.

`C-CLOCK-01..04` are proved in all three tiers: the engine oracle, the seeded
fuzz and the model.

## Checker

```bash
python tools/constraints/check_match_clock_constraints.py --check --print-summary
python tools/constraints/check_match_clock_constraints.py --plants --print-summary
python tools/constraints/check_match_clock_constraints.py --oracle scripts/sim/match_engine/match_clock_constraints.gd
python tools/constraints/check_match_clock_constraints.py --alloy tools/formal/match_clock/model.als
```

Tier A is `MatchClockConstraints.audit(scope, engine)`, dispatched from the
period-penalty path and enabled only in tests. Tier B is
`tests/test_match_clock_fuzz.gd`. Tier C is `tools/formal/match_clock/`; each
broken variant ends a period on a pending penalty, moves the board, or lets a
rebound or second touch score.

The engine keeps the rule in `match_engine_period_penalty.gd`: the clock's
`_tick_clock_end` holds the period open while a penalty is pending or live, and
the end-of-period kick resolves on the strict Law 14 completion rule.

The sim does not model retakes for encroachment or keeper movement; that is an
explicit simplification.

Do not carry IDs in `.gd` comments; the registry is the machine view.
