# Added time constraints

Added time credits the named delays a referee measures after 2022 — goals,
injuries, cards, substitutions and significant restart delays — exactly once per
interruption; routine restarts never move the board. The machine view is
`data/added_time_constraints.json`; the prose mirror is
`data/added_time_constraints.md`. This page is the short domain guide.

- **One credit per interruption.** A booked foul awards one credit, not a card
  credit plus a free-kick credit. A goal and its kick-off are one. An injury and
  its replacement are one.
- **Routine restarts are free.** Throw-ins, corners, free kicks, goal kicks and
  kick-offs never credit on their own.
- **Each half earns its own board.** The tally resets at half time, and the
  second-half board is announced at 90:00 from second-half credits. Formulas and
  caps stay as published; extra-time boards carry no stoppage term.

`C-ADDED-01..06` are proved in all three tiers. The engine credits through one
path, `_credit_stoppage`, called from goals, cards, injuries and substitutions;
plain restarts pass through it and earn nothing.

## Checker

```bash
python tools/constraints/check_added_time_constraints.py --check --print-summary
python tools/constraints/check_added_time_constraints.py --plants --print-summary
python tools/constraints/check_added_time_constraints.py --oracle scripts/sim/match_engine/added_time_constraints.gd
python tools/constraints/check_added_time_constraints.py --alloy tools/formal/added_time/model.als
```

Tier A is `AddedTimeConstraints.audit(scope, record)`, called from
`_credit_stoppage` and the two half-board builders behind the
`AddedTimeConstraints.enabled` test switch. Tier B is
`tests/test_added_time_fuzz.gd`. Tier C is `tools/formal/added_time/`; each
broken variant removes one fact.

Do not carry predicate IDs in `.gd` comments; the registry is the machine view.
