# Knockout constraints

The watched knockout tie's decider: the round's own rule decides on the pitch,
the engine owns the result, and every reading of that tie agrees. This page is
the prose view. The machine view is `data/knockout_constraints.json`, and this
file mirrors the wiki page, so both move in the same change.

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/knockout/` | CI tier 2, never the merge gate |

## The predicates

| ID | Meaning | Tiers |
|----|---------|-------|
| C-KO-01 | A watched deciding leg's recorded score, extra-time goals, shootout score and winner equal the engine's, and no decider is drawn again for that leg. | A, B |
| C-KO-02 | A watched leg plays extra time only when its round's rule allows it for that leg, never in a first leg, and a straight-to-kicks round takes kicks at 90. | A, B |
| C-KO-03 | Every reading of a decided tie names the same 120-minute score, the same shootout score and the same winner. | A, B |
| C-KO-04 | The shootout's takers are the players on the pitch at the final whistle, each takes once before any repeat, the keeper takes only when no outfielder is left, and a short side takes no extra kick. | A, B, C |

## The defects this domain fixes

- **A watched result nobody watched.** A watched cup or continental deciding
  leg used to record the engine's 90-minute score, then re-draw extra time and
  the shootout from the save seed, so the bracket could crown a winner the
  player never saw. The engine now owns the decider: its extra-time goals, its
  shootout tally and its winner land in the fixture row and the tie.
- **Straight-to-pens rounds playing extra time.** A watched Carabao early round
  that ends level used to play extra time, then take kicks, when the round's own
  rule says kicks at full time. The engine gained a straight-to-kicks mode, and
  the watched leg takes kicks at 90 with no extra period and no extra-time bench
  grant.
- **Two shootout laws.** The engine and `LeagueShootout` picked takers and
  chances differently, so an auto tie and a watched tie between the same clubs
  could settle differently. One law (`ShootoutLaw`) now names the takers,
  their order and the chance, and a short side takes no extra kick.
- **Readings that disagreed.** The fixture row stored goals only, so the match
  report could not print pens. The fixture row now carries `pens_home`,
  `pens_away` and `tie_winner`, and the report, the bracket, the Europe reading
  and the podium read them.

## Plants and dispatch

`data/knockout_plants.json` names every known-defect plant once: `name`,
`expected` `C-*` ids, `scope` and `sql`. A plant flagged `miss` is the must-miss
control: its SQL touches no checked row, so it must never report its id.

The runtime oracle exposes `KnockoutConstraints.scan(scope)` and an inert
`after_tie(fixture_id)` gated by `audit_enabled`. The seeded fuzz lives in
`tests/test_knockout_fuzz.gd`. The tier-C Alloy model at
`tools/formal/knockout/` proves the shootout law; its broken variants produce a
counterexample on CI tier 2.

## Where the rules live

- The engine decider: `scripts/sim/match_engine/match_engine_decider.gd`.
- The watched record path: `LeagueSeasonWatch.record_engine`.
- The shared shootout law: `scripts/sim/shared/shootout_law.gd`.
- The auto and watched tie settler: `LeagueTieDecider` / `LeagueCupTie`.

## For agents

- Registry: `data/knockout_constraints.json`; mirror: this page.
- Checker: `python tools/check_knockout_constraints.py --check --print-summary`,
  `--plants`, `--oracle scripts/sim/league/knockout_constraints.gd`,
  `--alloy tools/formal/knockout/model.als`.
