# Match trace constraints

The debug-mode live match trace's named invariants: tracing never changes the
match, the traced action ledger reconciles with the engine's own stats, and the
10 Hz frames are faithful to engine state. The machine view is
`data/match_trace_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

Many entries share one sim tick, so order is checked on `seq` (strict) with
`sim_tick` and `clock` non-decreasing.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-TRACE-01 | Same seed with `trace_enabled` on vs off ends with identical RNG state, score, stats, events, clock, ball and player state. | A, B |
| C-TRACE-02 | Traced `pass`/`shot`/`save`/`goal` counts per team equal `stats` and `score`; `seq` strictly increases; `sim_tick` and `clock` never go back. | A, B |
| C-TRACE-03 | Every frame sits on the six-tick grid in increasing order and matches engine ball and player kinematics at that tick (±0.02 m). | A, B |

There is no tier C: the facts are observational equalities over one run pair,
so an Alloy model would only restate the oracle.

## Checker

```bash
python tools/constraints/check.py --domain match-trace --check --print-summary
python tools/constraints/check.py --domain match-trace --plants --print-summary
python tools/constraints/check.py --domain match-trace --oracle scripts/sim/match_engine/match_trace_constraints.gd
godot --headless --path . --script res://tools/sim/match_trace.gd -- 4 31000
```

Tier A is `MatchTraceConstraints.audit` over traced matches. Tier B is the
seeded run-pair fuzz in `tests/test_match_trace_constraints.gd` and the full
match harness `tools/sim/match_trace.gd`.

## For agents

- Registry: `data/match_trace_constraints.json`; mirror: this page.
- Plants: `data/match_trace_plants.json`.
- Oracle: `scripts/sim/match_engine/match_trace_constraints.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
