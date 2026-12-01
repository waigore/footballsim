# Match phase constraints

The match phase machine's named invariants: which phases follow which, how a
goal returns to a kickoff, how restarts, the clock gates and the shootout move
the match, and the offside sub-state. This page is the prose view; the machine
view is `data/match_phase_constraints.json`, and this file mirrors the wiki
page of the same name, so both move in the same change. The checker
`python tools/check_match_phase_constraints.py --check --print-summary` fails
when an ID is on one side and not the other, when an ID repeats, when an entry
has neither tiers nor a deferral, or when a tier is not A, B or C.

The phase machine is spread across the clock, the decider, the restarts, the
rules and the shootout; the base clock stubs extra time and the shootout and the
leaf scripts override them. This domain proves the leaf behaviour. It does not
own the send-off log (`C-MATCH-*`) or the substitution windows (`C-SUB-*`); it
cites them.

| ID | Meaning | Tiers |
|----|---------|-------|
| C-PHASE-01 | Every phase transition is legal and only the listed transitions exist. | A, B, C |
| C-PHASE-02 | A goal scores once and returns to a kickoff for the conceding side. | A, B, C |
| C-PHASE-03 | Half-time, full-time, extra time and shootout gates follow the clock and the tie state. | A, B, C |
| C-PHASE-04 | Each restart has the correct kind and team for the event that caused it. | A, B, C |
| C-PHASE-05 | The score equals the goal events; shootout kicks never change the score. | A, B, C |
| C-PHASE-06 | A sent-off player never returns. | A, B, C |
| C-PHASE-07 | Offside position at a teammate's kick: in the opponents' half and nearer the goal line than the ball and the second-last opponent. | C (A/B deferred #847) |
| C-PHASE-08 | Offside position alone is not an offence: only defined involvement is. | C (A/B deferred #847) |
| C-PHASE-09 | Deliberate play resets the offside phase; a deflection or a save does not. | C (A/B deferred #847) |
| C-PHASE-10 | A direct goal kick, throw-in or corner does not create an offside offence. | C (A/B deferred #847) |
| C-PHASE-11 | One whistle per phase: one player count, one team count, one restart, flags cleared. | C (A/B deferred #847) |

Tiers name the proof that owns the predicate:

| Tier | Proof | Runs |
|------|-------|------|
| A | Runtime oracle, check only | sandbox and tests now; debug builds assert |
| B | Seeded property fuzz | CI tier 2, never the merge gate |
| C | Alloy model at `tools/formal/match_phase/` | CI tier 2, never the merge gate |

## The silent drift this domain fixes

A restart for the wrong team, a goal without its kickoff, or a shootout that
moves the match score reads as a normal result. The same kickoff is reached from
a goal, half-time and the extra-time break, so an example test samples only a
few orders. The oracle checks the engine at each natural commit; the fuzz samples
sequences; the model proves the design over every event order.

Offside is live in the engine; `C-PHASE-07..11` stay model-ahead (tier C plus a
deferred block) until the oracle and fuzz land on #847.

## Where the rules live

- The laws: the wiki Simulation rules.
- The send-off log: `match-report`.
- The substitution windows: `substitutions`.

## For agents

- Registry: `data/match_phase_constraints.json`; mirror: this page.
- Checker: `python tools/check_match_phase_constraints.py --check`,
  `--plants`, `--alloy tools/formal/match_phase/model.als`, `--oracle
  scripts/sim/match_engine/match_phase_constraints.gd`.
- Do not carry IDs in `.gd` comments; the registry is the machine view.
