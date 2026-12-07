# Stamina constraints

The stamina law's named invariants. The machine view is `data/stamina_constraints.json`;
this page mirrors the wiki page of the same name, so both move in the same change.

A player's condition is one number per body. Inside a match it is spent by how hard the
body moves; between fixtures it is carried in the save and recovered a little each day.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-STAM-01 | Match stamina stays inside 0.25 to 1.0 every tick, and season condition stays inside 0 to 1. | A, B, C |
| C-STAM-02 | The XI and the bench open at their own carried condition clamped to 0.25 to 1.0, and a substitute enters at his own carried condition rather than fresh. | A, B |
| C-STAM-03 | Stamina only falls during play and only rises at the half-time break (plus 0.06) and the extra-time breaks (plus 0.03), each capped at 1.0. | A, C |
| C-STAM-04 | Equal exertion and equal stamina rating drain equally; a home body drains strictly less than an away body at the same exertion, and a neutral venue drains at the plain rate. | A, B, C |
| C-STAM-05 | Movement scales by 0.70 plus 0.30 times stamina, and the fatigue-injury chance reads 0.25 plus 0.55 times one minus stamina for the most fatigued outfielder. | A, B |
| C-STAM-06 | A player's end-of-match stamina becomes his carried condition, only a calendar day raises condition, and the season boundary resets it to 1.0. | A, B, C |
| C-STAM-07 | A fresher equal-overall player is never passed over for a place, and a body below 0.40 condition only starts when the side cannot field eleven. | A, C |
| C-STAM-08 | The auto path's assumed-exertion drain uses the same law form as the watched engine, so a body tires the same way whether or not the fixture is watched. | A, C |

## Checker

```bash
python tools/constraints/check_stamina_constraints.py --check --print-summary
python tools/constraints/check_stamina_constraints.py --plants --print-summary
python tools/constraints/check_stamina_constraints.py --oracle scripts/sim/league/stamina_constraints.gd
python tools/constraints/check_stamina_constraints.py --alloy tools/formal/stamina/model.als
```

## For agents

- Registry: `data/stamina_constraints.json`; mirror: this page.
- Tier A: `StaminaConstraints.audit(scope, record)` called from `tests/test_stamina_law.gd`,
  behind the `StaminaConstraints.assert_on_breach` test switch. The engine's drain lives in
  `AttrStamina.drain` and `match_engine_play.gd`; carry-over in `season_condition.gd`.
- Tier B: `tests/test_stamina_fuzz.gd`.
- Tier C: `tools/formal/stamina/`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
