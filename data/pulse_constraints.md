# Pulse constraints

The World Pulse promise's named invariants. The machine view is
`data/pulse_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

World Pulse reads seat pressure, club form, financial state, and player signals
from the current season's stored rows. Its hot-seat bands restate the
`JobExitLaw` sack chance — `c = clamp((pressure - (board_patience - 0.40)) *
0.20, 0, 0.20)` — so a displayed band never disagrees with a sacking. Reading
the detector is read-only: nothing is written, and every dated beat names the
row that backs it.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-PULSE-01 | Every displayed hot-seat band agrees with the JobExitLaw sack chance: On the Brink at the 0.20 cap or pressure above 0.75, Under Pressure in (0.10, 0.20), Scrutiny in (0, 0.10], Secure at zero including fewer than six league games and the 28-day honeymoon, and no band for a vacant seat; bands never become less severe as pressure rises or board patience falls. | A, B |
| C-PULSE-02 | Two reads of the same save state at the same date return identical bands, arcs, beats, and ranking order. | A, B |
| C-PULSE-03 | The Pulse detector writes no database row, and every beat cites a backing row stored for the current season. | A, B |

## Checker

```bash
python tools/constraints/check.py --domain pulse --check --print-summary
python tools/constraints/check.py --domain pulse --oracle scripts/sim/league/pulse_constraints.gd
```

Tier A is the runtime oracle in `scripts/sim/league/pulse_constraints.gd`; it
scans `bands` and `cards` on the open save. Tier B is the seeded fuzz tail of
`tests/test_pulse_constraints.gd`, which repeats the scans across seeded saves
and quick state changes.

## For agents

- Registry: `data/pulse_constraints.json`; mirror: this page.
- Tier A: `PulseConstraints.scan("bands")` and `PulseConstraints.scan("cards")`.
- Tier B: the seeded fuzz in `tests/test_pulse_constraints.gd`.
- The detector is `scripts/data/world_pulse*.gd`; band math is
  `scripts/sim/shared/job_pressure.gd`.
