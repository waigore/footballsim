# Knockout constraints

The watched decider's named invariants. The machine view is
`data/knockout_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

A watched cup or UEFA tie is one game. The round's own rule decides whether the
deciding leg plays extra time or takes kicks at ninety, the engine owns the
score, the extra-time goals, the shootout and the winner, and the season records
what the player watched instead of drawing the decider again.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-KO-01 | A decided tie's aggregate is the sum of its played leg scores: the engine's watched result is the only one recorded, and no decider goal is drawn a second time. | A, B, C |
| C-KO-02 | A watched deciding leg plays extra time only when its round's rule allows it, takes kicks at ninety only in a round without extra time, never does either in a first leg, and only when the aggregate before it is level. | A, B |
| C-KO-03 | A deciding leg's fixture row and its tie row name the same 120-minute score, extra-time flag, shootout score and winner. | A |
| C-KO-04 | Shootout takers are the players on the pitch at the final whistle, best first with the keeper last, each takes once before any repeat, a short side takes no extra kick, and the auto path names takers from the club's own XI with the same per-taker chance. | A, B, C |
| C-KO-05 | A round whose rule is host=draw pairs the clubs in draw order with the first club drawn at home; a differing tier never swaps the pairing, so the early FA Cup rounds no longer force the lower division club home. | A, B |
| C-KO-06 | Every installed tie in a round whose rule is host=neutral carries the round's named venue on both its cup tie row and each of its fixture rows. | A, B |
| C-KO-07 | A neutral tie is settled with no home-advantage term: its Poisson home and away multipliers give both clubs the same expected goals as the neutral baseline, and the watched engine turns its home advantage off. | A, B |

## Checker

```bash
python tools/constraints/check_knockout_constraints.py --check --print-summary
python tools/constraints/check_knockout_constraints.py --plants --print-summary
python tools/constraints/check_knockout_constraints.py --oracle scripts/sim/league/knockout_constraints.gd
python tools/constraints/check_knockout_constraints.py --alloy tools/formal/knockout/model.als
```

Tier A is `KnockoutConstraints.scan("knockout")`, also registered on
`ConstraintOracles.after("rollover", …)`. The shared shootout law is
`LeagueShootout`; the engine reads `chance`, `decided` and `limit_for` from it.
Tier B is the seeded fuzz tail of `tests/test_knockout_constraints.gd`. Tier C
is `tools/formal/knockout/`;
the broken variants re-draw a decided result and let a repeat taker jump the
queue.

Hosting reads the round's fresh rule row, not the cached repository, so a plant
can mutate `competition.rules` and trip `C-KO-05`. `LeagueCup.host_order` owns
the draw-order pairing, `LeagueTieStore.install_round` stamps the venue on the tie
and its fixtures, and `LeagueCupTie.neutral_modifiers` flattens the Poisson
home edge for a neutral round.

Do not carry IDs in `.gd` comments; the registry is the machine view.