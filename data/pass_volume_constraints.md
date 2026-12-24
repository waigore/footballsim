# Pass volume constraints

The combined-attempt distribution for open play: how many passes both sides
attempt across a regulation match, how rare the 1600-attempt tail must be, how
the attempt counter is allowed to behave, how the decide cadence tracks the
live tempo knob, and how pressure releases the ball without a dead zone. The
machine view is `data/pass_volume_constraints.json`; this page mirrors the wiki
page of the same name, so both move in the same change.

A match means regulation 90 minutes plus added time. The league engine never
plays extra time, so every sampled match is one league match per seed.
Attempts are counted in `pass_ball`, keeper and restart passes included;
completions are claimed on a teammate receiving the ball.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-PASS-01 | Combined full-match attempts have a pooled median inside the 1000 to 1400 central band, with p10 inside 900 to 1200 and p90 inside 1150 to 1600. | B |
| C-PASS-02 | At most 3 of a 40-match seeded sample reach 1600 combined attempts. | B |
| C-PASS-03 | A team's attempt counter never falls and never sits below its completion count, so it is monotone and uncapped. | A |
| C-PASS-04 | The envelope file exists with its pass-count source, link, and p10/p50/p90 bands. | A |
| C-PASS-05 | The decide cooldown shortens with live tempo and pressure, keeps deep attack no slower than open play, holds neutral open play inside 1 to 2.5 s, and stays inside 0.15 to 3.6 s. | A, B |
| C-PASS-06 | Pressure release has one shared wake/relief threshold, new pressure interrupts a carry only after the short control floor and confirmation window, and sustained pressure caps the wait across a carry. | A, B |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded full-match harness | `tools/sim/pass_volume.gd` over 40 seeds |

## Envelope

| Band | Gate |
|------|------|
| p10 combined attempts | 900 to 1200 |
| p50 combined attempts | 1000 to 1400 |
| p90 combined attempts | 1150 to 1600 |
| rare high tail | at most 3 of 40 matches at 1600+ |

The soft p10 and p90 bands stop a centred median alone from passing; a U-shaped
sample fails its p10. The tail gate is a rarity check, not a clamp: a high total
remains possible, it just stays rare.

The envelope is `data/pl_pass_volume_envelope.json`, sourced from the 2023-24
Premier League squad passing totals (StatMuse, mirroring FBref): each club's
season attempts divided by 38, then the 380 ordered pairings of those rates give
the implied combined-attempt distribution. The revised target moves the central
band to 1000-1400 so open-play decisions can keep a natural rhythm while the
soft bands still require a shaped spread and a rare 1600+ tail.

## Decide cadence

`MatchAIPlanning.decide_cadence(tempo, pressure, deep_attack)` is the one
cooldown law:

- base `0.15 s` deep attack × `2.08`, and `0.68 s` open play × `3.65`;
- multiplied by `clamp(1 + (0.5 − tempo) × 0.9, 0.55, 1.60)`, so a higher live
  tempo decides sooner and a lower tempo recycles slower, bounded at both ends;
- multiplied by `1 − 0.18 × pressure`, the pressure compression;
- floored at `0.15 s`, with `0–0.12 s` jitter.

At neutral tempo `0.5` open play is about `2.48 s`; club tempo `0.54–0.62`
puts it around `2.2–2.4 s`. The tightened cadence bound is `0.15–3.6 s`, with
neutral unpressed open play held to `2.5 s` or less. Goal-clip intent
re-enactments keep the pre-calibration `2.08` open scale so clips still reach
the delivery deadline.

## Pressure release

`MatchCadenceSheet.PRESSURE_RELEASE` is one shared value (`0.5`, about `3.0 m`
for one pressing defender). A carrier at or above it gets the flat pressure
relief pass bar (`PASS_RELIEF_MARGIN`, `0` against `1.60` in open midfield)
immediately, so waking under pressure never sits in a threshold dead zone.

A pressured claim decides after the short `0.35 s` control floor. New pressure
arriving during an active calm carry cooldown interrupts it after that same
floor once it has persisted through the confirmation window
(`PRESSURE_CONFIRM`, `1.30 s`), and a calm decision re-arms that wake for the
next arrival. Once pressure is sustained, each decision resets the next wait
to the cadence capped by `PRESSURE_HOLD_CAP` (`3.00 s`), so a carry cannot
stall for multi-second dribbles; the wait is still capped after the first
decision, not only on receipt.

A pass must beat the dribble score by `1.60` in the middle and defensive thirds.
The final third and cross/through balls keep the pre-tuning bar (`0`); the
shared pressure threshold lowers the midfield bar to `0` while pressure is on. Shots and goals are not clamped; the Poisson scoring envelope
remains the guard on the scoreline model.

## Checker

```bash
python tools/constraints/check.py --domain pass-volume --check --print-summary
python tools/constraints/check.py --domain pass-volume --plants --print-summary
python tools/constraints/check.py --domain pass-volume \
  --oracle scripts/sim/match_engine/pass_volume_constraints.gd
```

Tier A is `PassVolumeConstraints.audit(engine, scope)`, dispatched from the
half-time and full-time clock arms behind the same test-only `enabled` switch as
`match_shape_constraints.gd`, never aborting a release match.

Tier B is the calibrated full-match harness:

```bash
godot --headless --path . --script res://tools/sim/pass_volume.gd -- 40 20000
```

It exits non-zero when the median, a soft band, or the 1600-attempt tail gate
fails. The scoring envelope and Poisson gates stay the guard on shot and goal
volume after a cadence change.

## For agents

- Registry: `data/pass_volume_constraints.json`; mirror: this page.
- Decide cadence is `MatchAIPlanning.decide_cadence(tempo, pressure, deep_attack)`;
  pressure release is `MatchCadenceSheet.pressure_on`, `receipt_wait`, and `due_check`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
