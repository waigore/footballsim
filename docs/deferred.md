# Deferred

Refresh via
[`audit-deferred-agent`](../.agents/skills/audit-deferred-agent/SKILL.md).
Rules: [wiki](https://github.com/waigore/footballsim/wiki).

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, open play, restarts, ET/pens | `scripts/sim/`; DR-20261126-12 |
| Added time; ET benches; injuries; bans; ban re-scope | DR-20261122-03 / 28-34 / 29-01 / 29-03 / 30-05; #492/#721 |
| Live tactics + IFAB substitutions | DR-20261122-05 |
| Poisson / Dixon–Coles; λ envelope; finishing | `poisson_model.gd`; DR-20261122-04 / 24-08 / 25-19 / 26-07/08 / 28-21 |
| PL + ENG/ESP/GER/ITA pyramid pairs | `data/`; DR-20261123-01 / 13 / 17 / 18 / 28-33 |
| Season saves; multi-league; play-offs; Relegation | `league_season.gd`; DR-20261124-01 / 06 / 26-10 / 14 / 17 |
| Chrome: system sheet, Resume Season, hubs, phone tap, `SKIP` | DR-20261124-07 / 03; DR-20261126-01; DR-20261128-02/03/05; DR-20261201-01; #805 |
| Live `tempo`; shape-pass; woodwork; interceptions; momentum | DR-20261122-02 / 25-01 / 02 / 11 |
| Whistle; roundup; encyclopedia; ToI; goal clips | DR-20261125-04 / 07–09; DR-20261130-01 / 10; #753/#780–#784 |
| Club ids; player UUIDs; assists; FC cards; cross-surface moves | DR-20261128-16 / 19 / 20; #454/#581 |
| Domestic cups + pools; bracket/draw ceremony | DR-20261128-17 / 22 / 36; #455–#506 |
| UEFA sim/hub; pots; lists; List A reopen | DR-20261128-15 / 35 / 38; DR-20261130-07; #481 |
| Multi-season settle, archive, age/retire | DR-20261128-30; #440 |
| Contracts, windows, money, deals, loans, clearance | #441–#447; DR-20261130-06 / 08 / 09 |
| Market AI; youth; news; god UX; sandbox | #450–#453, #473 |
| Registration; permits; list repair; FFP sanctions; U21 | DR-20261128-41/42/29-02; DR-20261130-03/04; DR-20261201-02; #448/#449/#713/#677/#775 |
| Constraint registry; amortisation; season + match-phase | DR-20261129-04; #587–#588; #670–#676/#696/#826/#832 |
| Cup-tied; cup AUTO cards / availability | #622; DR-20261129-10 |
| Wars; wage; arrears; prize + C-PRIZE | DR-20261129-05–11; #597–#599 |
| House yellow; per-league cut-offs | DR-20261129-12; #660; #704 |
| Watched knockout decider; one shootout law | DR-20261130-02; #702 |

## Remaining gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Native match hot loop | DR-20261123-02; GDScript tick, budget `playtests/census/census_lib.gd` |

Model-ahead (C, A deferred): offside `C-PHASE-07..11` (#847), takers `C-KO-04`
(#848), cup-tied `C-ELIG-08`/`09` (#851). UX Cups draw reveal still Ahead
(`tests/test_league_cup_ui.gd`).

## Next pick

**Native match hot loop** (DR-20261123-02) — a performance ceiling, not a
missing rule. Lower `CENSUS_MATCH_BUDGET_MS` when it lands; the wiki names an
older figure (wiki pass).

## Out of scope / blocked

- Club-manager career, player tactics, VAR, weather, referee bias, photoreal or
  3D: non-goals / Match Out.
- Training, live data, mid-season seed refresh, development, coefficient roll:
  Season Out; DR-20261128-25 / 30.
- Concussion subs, extra injury stoppage: Substitutions Out; DR-20261122-05.
- Licensed data past ENG/ESP/GER/ITA, stubs OK: DR-20261123-01 / 28-15 / 28-18 / 28-33.
- Serie C, Primera Federación, ITA Relegation: Season Out.
- UEFA FFP, Super Cup, live FX: Finances/Transfers/UEFA Out; DR-20261128-24 / 29.
- Cup replays, deep qualifying, away goals, further geography: Domestic cups Out.
- Match HUD under the non-match type rule: DR-20261124-03.
