# Pass volume constraints

The combined-attempt distribution for open play: how many passes both sides
attempt across a regulation match, how rare the 1600-attempt tail must be, how
the attempt counter is allowed to behave, how the decide cadence tracks the live
tempo knob, and how pressure release avoids a dead-zone. The machine view is
`data/pass_volume_constraints.json`; this page mirrors the wiki page of the same
name, so both move in the same change.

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
| C-PASS-05 | The decide cooldown shortens with live tempo and pressure, keeps deep attack no slower than open play, and stays inside 0.15 to 2.5 seconds. | A, B |
| C-PASS-06 | Pressure release has no dead-zone: waking up under pressure guarantees the lowered pass-margin relief is active below the free-play bar, a single pressing defender closing to roughly 3 to 4 metres triggers single-tier wake-up and relief while one 5 metres away does not, stacked hard pressure keeps the tighter fast control floor, a pressured claim waits no longer than its tier's control floor, and sustained pressure caps the wait across an active carry. | A |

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

The soft p10 and p90 bands stop a centred median alone from passing; a U-shaped
sample fails its p10. The tail gate is a rarity check, not a clamp: a high total
remains possible, it just stays rare.

The envelope is `data/pl_pass_volume_envelope.json`, sourced from the 2023-24
Premier League squad passing totals (StatMuse, mirroring FBref): each club's
season attempts divided by 38, then the 380 ordered pairings of those rates give
the implied combined-attempt distribution. The attempt series sets the spread
reference (p10 761, p50 940, p90 1131), and the calibrated 1000 to 1400 central
band leaves build-up rhythm headroom with rarer high tails. The soft bands widen
the attempted source spread to the match-level spread the engine plays.

## Decide cadence

`MatchAIPlanning.decide_cadence(tempo, pressure, deep_attack)` is the one
cooldown law:

- base `0.15 s` deep attack × `2.08`, and `0.68 s` open play × `2.4`;
- multiplied by `clamp(1 + (0.5 − tempo) × 0.9, 0.55, 1.60)`, so a higher live
  tempo decides sooner and a lower tempo recycles slower, bounded at both ends;
- multiplied by `1 − 0.18 × pressure`, the existing pressure compression;
- floored at `0.15 s`, with `0–0.12 s` jitter.

At the neutral tempo `0.5` that is `0.31 s` deep and `1.63 s` open; club tempo
`0.54–0.62` puts the open base at `1.5–1.6 s`, before pressure compression, so
unpressed carriers in the defensive and middle thirds decide in roughly `1–2 s`.
The same cooldown starts when a player claims the ball, so a one-touch chain
cannot bypass the cadence by deciding instantly on receipt. Intent-driven goal
re-enactments keep the `2.08` open scale so their clips still reach the delivery
deadline. Dribble runs stretch with the remaining hold and clamp their target
inside the playable pitch with a `1.0 m` touchline and goal-line inset.
Proactive runs still commit inside `1.6 s` of the next decision. The cadence
bound is `0.15–2.5 s`.

Pressure release has two tiers on the summed `6 m` pressure scale.
`PRESSURE_RELEASE = 0.33` is the single-defender threshold: one pressing
defender adds `1 − d / 6` pressure, so one inside roughly `4 m` (`0.33` at
`4 m`, `0.50` at `3 m`) wakes the carrier and lowers the pass bar to
`PASS_SINGLE_MARGIN = 1.65` against the `1.95` free-play bar, while one `5 m`
away (`0.17`) does not. `HARD_PRESSURE_RELEASE = 1.10` keeps the original
stacked-pressure tier with its `0.35 s` control floor and `0` pass bar.
Waking up under pressure and the pass-margin relief share their tier, so there
is no dead-zone where a carrier wakes but still faces the steep midfield bar.
Pressure interrupts an active carry cooldown after its tier's control floor
(`1.35 s` single, `0.35 s` hard), and sustained pressure keeps capping the wait
across a carry rather than firing only once on receipt. The tackle chance scale
is calibrated to `0.075` so challenges stay in the `12–25` per-side band without
breaking the scoring smoke.

A pass must beat the dribble score by `1.95` in the middle and defensive thirds
outside pressure, by `1.65` under single-defender pressure, and by `0` under
hard pressure, in the final third, or for cross/through balls. The standard
shot threshold is `1.02` with xG weight `6.5` so shot selection stays inside
the scoring smoke and census bands. Shots and goals are not clamped; the live support figures print
beside the gate, and the Poisson scoring envelope remains the guard on the
scoreline model.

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
fails. The duel survey (`tools/sim/duel_survey.gd`), movement bands
(`tools/sim/match_movement_eval.py`), and Poisson scoring smoke
(`tools/sim/scoring_smoke.gd`) stay the guard on tackles, duels, movement and
goals after a cadence change.

## For agents

- Registry: `data/pass_volume_constraints.json`; mirror: this page.
- Decide cadence is `MatchAIPlanning.decide_cadence(tempo, pressure, deep_attack)`;
  the pre-tuning `0.30–0.55s` recycle is not the target.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
