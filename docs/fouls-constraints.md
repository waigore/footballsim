# Foul constraints

A foul is a failed challenge. Its geometry decides whether it denied a
goalscoring opportunity, and geometry plus where it landed decides the restart
and the card. The machine view is `data/fouls_constraints.json`; the prose
mirror is `data/fouls_constraints.md`. This page is the short domain guide.

- **One geometry, the keeper counts.** A last-man (DOGSO) foul needs the victim
  in the opponents' half and past the attacking `0.62 × length` band, with at
  most one opponent between him and the goal line — the keeper included. One
  outfielder plus the keeper is two, so it is not DOGSO.
- **Outside the defender's own box, always a straight red and a free kick.** No
  roll; the foul is a red every time.
- **Inside that box, a yellow and a penalty.** A prior yellow becomes a
  second-yellow send-off on the ordinary card path.
- **Ordinary fouls keep the yellow band.** A non-DOGSO foul rolls the ordinary
  ~11% yellow (and a second yellow becomes a red); it never takes the
  straight-red path.
- **AUTO stays scoreline-only.** Poisson and the synthetic report keep their
  own card priors and invent no DOGSO test; a watched match writes the card and
  any send-off into the engine log, the report and the season book.

`C-FOUL-01..04` are proved in all three tiers. Handball (#825) is a separate
red-in-box offence and stays out of scope; serious foul play and violent conduct
stay out of scope; suspensions still treat every straight red as the same
one-match ban.

## Checker

```bash
python tools/constraints/check_fouls_constraints.py --check --print-summary
python tools/constraints/check_fouls_constraints.py --plants --print-summary
python tools/constraints/check_fouls_constraints.py --oracle scripts/sim/match_engine/fouls_constraints.gd
python tools/constraints/check_fouls_constraints.py --alloy tools/formal/fouls/model.als
```

Tier A is `FoulConstraints.audit(scope, record)`, called from the engine's
`_award_foul` behind the `FoulConstraints.enabled` test switch. Tier B is the
seeded corpus in `tests/test_foul_and_handball_constraints.gd`. Tier C is
`tools/formal/fouls/`; each broken variant removes one fact.

Do not carry predicate IDs in `.gd` comments; the registry is the machine view.
