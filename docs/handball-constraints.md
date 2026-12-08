# Handball constraints

Handball is an arm stopping a shot in flight. Where it lands decides the restart
and the card; the keeper is exempt in his own area. The machine view is
`data/handball_constraints.json`; the prose mirror is
`data/handball_constraints.md`. This page is the short domain guide.

- **In the box, the offender is booked and the kick is from the mark.** A
  defender who handles a shot inside his own penalty area concedes a penalty
  placed on the penalty mark, never at the point of contact, and is shown a
  yellow — or a second yellow and a send-off when he is already booked.
- **Outside the box, no card.** A free-kick handball is a restart only.
- **The keeper is exempt.** Handling in his own area is never a handball.
- **AUTO stays scoreline-only.** Poisson and the synthetic report do not invent
  handball; a watched match writes the card and any send-off into the engine
  log, the report and the season book like a foul booking.

`C-HANDBALL-01..03` are proved in all three tiers. The house rule softens the
Laws' red for denying a goal: the trigger is a chance block, not a deliberate
punch, so outside the box it stays restart-only.

## Checker

```bash
python tools/constraints/check_handball_constraints.py --check --print-summary
python tools/constraints/check_handball_constraints.py --plants --print-summary
python tools/constraints/check_handball_constraints.py --oracle scripts/sim/match_engine/handball_constraints.gd
python tools/constraints/check_handball_constraints.py --alloy tools/formal/handball/model.als
```

Tier A is `HandballConstraints.audit(scope, record)`, called from the engine's
`_award_handball` behind the `HandballConstraints.enabled` test switch. Tier B is
`tests/test_handball_fuzz.gd`. Tier C is `tools/formal/handball/`; each broken
variant removes one fact.

Do not carry predicate IDs in `.gd` comments; the registry is the machine view.
