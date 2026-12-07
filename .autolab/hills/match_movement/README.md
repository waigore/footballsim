# match_movement

The frozen band-pass evaluator for the unified match movement model (#1149).
It runs a fixed seed bank of live open-play windows through headless Godot and
scores both sides of the ball against the real-world target bands plus hard
gates. This README is the contract the climbing agent reads through
`hills describe match_movement`.

## Task

The Match AI movement model — how a side defends as a compact sliding block and
attacks with typed off-ball runs — must land inside the frozen real-world target
bands and pass the hard gates. The model is standing in for real Premier League
optical-tracking movement: a block that shifts and compresses as one unit, and
carriers that commit and use runs.

**Free to vary:** the editable submission space is `MatchMovementParams` and the
Match AI shape/attack/defence/runs modules in the game repo
(`scripts/sim/match/`). **Fixed:** this evaluator, `data/match_movement_bands.json`,
and `tools/sim/movement_window.gd`. A climber may not edit them.

**Band-pass rule.** A submission passes iff every hard gate passes **and** every
banded metric falls inside its frozen band. A passing change is acceptable in CI
even without maximizing `score`; a climb is only needed when a metric falls out
of band (or to intentionally optimize inside the band).

## Submission format

A submission is a **directory** containing:

```
solution.json      {"metrics": "metrics.json"}   # optional saved aggregate
```

With no `metrics`, the evaluator runs the live window bank (needs Godot on
`PATH`). With a saved aggregate, it scores that JSON directly (fast, used by
`hills check`).

## Metric

| metric  | direction | meaning                                              |
|---------|-----------|------------------------------------------------------|
| `score` | max       | 0–1 closeness to the band targets; halved on any miss |

`passed` is the primary reading: hard gates green and all bands in range.

## Bands (frozen)

| metric | band | target |
|--------|------|--------|
| `width_oop_avg` | 28–42 m | 35 |
| `block_len_avg` | 22–38 m | 28 |
| `runs_per_10min` | 4–24 | 12 |
| `active_runner_share` | 0.01–0.85 | 0.55 |
| `run_to_pass` | 0.12–1.0 | 0.20 |
| `offsides_per_game` | 0–8 | 2 |
| `end_stamina_avg` | 0.35–1.0 | 0.80 |

Hard gates: `hard_ok`, `coupling_ok ≥ 0.70`, `rest_defence_share ≥ 0.95`,
`offsides_per_game ≤ 8`, plus the Poisson scoring smoke `poisson_goals_ok` and
`goals_xg_ok`.

## Poisson scoring smoke

After the windows, the evaluator runs `tools/sim/scoring_smoke.gd`: full 90-minute
headless matches on the first census seeds of the census anchors
(`mci_ips`, `mci_mci`), scored against the Poisson model's own λ for the same
fixtures and against the matches' displayed xG. This is the fast-gate tripwire
that stops a movement change from strangling the scoreline before the tier-2
census ever runs:

- `poisson_goals_ok` — pooled per-side mean goals within
  `10% + 1.96·√(λ/n)/λ` of the model λ, and the same check per anchor.
- `goals_xg_ok` — pooled goals within the census goals-vs-xG sampling tolerance.
- Tolerances adapt to the λ the model reports at run time; no goal constants
  are frozen here, so recalibration does not re-freeze the gate.
- Per-anchor goals, λ, gaps and tolerances are printed as diagnostics; they
  are the breadcrumbs for *why* the scoreline collapsed (blocked lanes,
  keeper pricing, shot diet).

## Parameters

| param   | default | meaning                          |
|---------|---------|----------------------------------|
| `godot` | godot   | Godot binary for a live run      |
| `metrics` | ""    | saved aggregate to score instead |

Pass one with `hills eval <dir> -H match_movement -p godot=/path/to/godot`.

## Test mode

`hills eval ... --final` also requires the tier-2 Poisson/census landing gate;
it is the final claim, not for iteration.

## What the evaluator will not do

- It will not score anything except through `hills eval`.
- It will not read a metric the submission computed; it runs the harness itself.
- Editing a report file invalidates its signature; `hills verify` catches it.
