# Pass volume constraints

The combined-attempt distribution for open play: how many passes both sides
attempt across a regulation match, how rare the 1000-attempt tail must be, how
the attempt counter is allowed to behave, and how the decide cadence tracks the
live tempo knob. The machine view is `data/pass_volume_constraints.json`; this
page mirrors the wiki page of the same name, so both move in the same change.

A match means regulation 90 minutes plus added time. The league engine never
plays extra time, so every sampled match is one league match per seed.
Attempts are counted in `pass_ball`, keeper and restart passes included;
completions are claimed on a teammate receiving the ball.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-PASS-01 | Combined full-match attempts have a pooled median inside the 700 to 900 central band, with p10 and p90 inside the envelope's soft bands. | B |
| C-PASS-02 | At most 3 of a 40-match seeded sample reach 1000 combined attempts. | B |
| C-PASS-03 | A team's attempt counter never falls and never sits below its completion count, so it is monotone and uncapped. | A |
| C-PASS-04 | The envelope file exists with its pass-count source, link, and p10/p50/p90 bands. | A |
| C-PASS-05 | The decide cooldown shortens with live tempo and pressure, keeps deep attack no slower than open play, and stays bounded. | A, B |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded full-match harness | `tools/sim/pass_volume.gd` over 40 seeds |

## Envelope

| Band | Gate |
|------|------|
| p10 combined attempts | 700 to 860 |
| p50 combined attempts | 700 to 900 |
| p90 combined attempts | 860 to 1100 |

The soft p10 and p90 bands stop a centred median alone from passing; a U-shaped
sample fails its p10. The tail gate is a rarity check, not a clamp: a high total
remains possible, it just stays rare.

The envelope is `data/pl_pass_volume_envelope.json`, sourced from the 2023-24
Premier League squad passing totals (StatMuse, mirroring FBref): each club's
season attempts divided by 38, then the 380 ordered pairings of those rates give
the implied combined-attempt distribution. The central mass is the completed
pass series (p50 782), while the attempt series sets the spread reference (p50
940, p90 1131); the calibrated target keeps the completed central mass with
rarer high tails. The soft bands span the completed and attempted source
percentiles, widened to the match-level spread the engine plays.

## Decide cadence

`MatchAIPlanning.decide_cadence(tempo, pressure, deep_attack)` is the one
cooldown law:

- base `0.15 s` deep attack × `2.08`, and `0.68 s` open play × `12.0`;
- multiplied by `clamp(1 + (0.5 − tempo) × 0.9, 0.55, 1.60)`, so a higher live
  tempo decides sooner and a lower tempo recycles slower, bounded at both ends;
- multiplied by `1 − 0.18 × pressure`, the existing pressure compression;
- floored at `0.15 s`, with `0–0.12 s` jitter.

At the neutral tempo `0.5` that is `0.31 s` deep and `8.16 s` open; club tempo
`0.54–0.62` puts the open base at `7.3–7.9 s`, before pressure compression. The
same cooldown starts when a player claims the ball, so a one-touch chain cannot
bypass the cadence by deciding instantly on receipt. Pressure compression and
the settled pressure-recycle break are unchanged. Intent-driven goal
re-enactments keep the pre-calibration `2.08` open scale so their clips still
reach the delivery deadline. The longer build-up hold is
paired with a dribble run whose target stretches with the remaining hold and
proactive runs that commit inside `1.6 s` of the next decision, so possession
slows without stalling attacks. The cadence bound is `0.15–12.0 s`.

A pass must beat the dribble score by `1.60` in the middle and defensive thirds.
The final third and cross/through balls keep the pre-tuning bar (`0`), so
attacking combination play, shots and runner passes behave as before while
midfield recycling is cut. Shots and goals are not clamped; the live support
figures print beside the gate, and the Poisson scoring envelope remains the
guard on the scoreline model.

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

It exits non-zero when the median, a soft band, or the 1000-attempt tail gate
fails. The scoring envelope and Poisson gates stay the guard on shot and goal
volume after a cadence change.

## For agents

- Registry: `data/pass_volume_constraints.json`; mirror: this page.
- Decide cadence is `MatchAIPlanning.decide_cadence(tempo, pressure, deep_attack)`;
  the pre-tuning `0.30–0.55s` recycle is not the target.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
