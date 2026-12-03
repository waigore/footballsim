# Deferred

Rules: [wiki](https://github.com/waigore/footballsim/wiki).

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, open play, restarts | `scripts/sim/`; DR-20261126-12 |
| Added time; ET benches; injuries; bans; re-scope | DR-20261122-03..30-05 |
| Live tactics + IFAB substitutions; tempo; shape-pass; woodwork; interceptions; momentum | DR-20261122-02..05, 25-11 |
| Keeper nomination + stand-in | `keeper_nomination.gd`; DR-20261201-06 |
| Poisson / Dixon–Coles; λ envelope; finishing | `poisson_model.gd`; DR-20261122-04..28-21 |
| PL + ENG/ESP/GER/ITA pyramids | `data/`; DR-20261123-01..28-33 |
| Season saves; multi-league; play-offs; relegation; settle, archive, age/retire | `league_season.gd`; DR-20261124-01..26-17, 28-30 |
| Chrome: system, Resume Season, hubs, phone, `SKIP`, rhythm | DR-20261124-07..28-05; DR-20261201-01..03-01 |
| Whistle; roundup; encyclopedia; ToI; goal clips | DR-20261125-04..30-10 |
| Club ids; UUIDs; assists; FC cards; moves | DR-20261128-16..20 |
| Cups + pools; rail; draw reveal; FA Cup first-drawn; neutral venues, no home edge; cup-tied + oracle; cup AUTO cards | DR-20261128-15..17, 28-36; DR-20261129-10; DR-20261130-07; DR-20261201-04 |
| Contracts, windows, deals, loans, clearance | DR-20261130-06..09 |
| Market AI; youth; news; god UX; sandbox; wars; wage; arrears; prize + C-PRIZE | DR-20261129-05..11; #450–#453, #473 |
| Registration; permits; repair; FFP sanctions; U21 | DR-20261128-41..30-04; DR-20261201-02 |
| Constraint registry; amortisation; season + match-phase | DR-20261129-04 |
| Offside; box handball; penalty mark; seven-player floor; abandon; forfeit; last-man foul geometry | DR-20261201-03..05, 11..12; C-PHASE-07..11, C-HANDBALL-01..03 |
| House yellow; per-league cut-offs | DR-20261129-12 |
| Watched knockout; shootout + takers oracle; added-time catalog; Law 14 penalty period; healing; clip re-enactment | DR-20261130-02, 20261201-07..10 |
| Manager shapes + matchday choice | DR-20261202-01 |
| Weather on both scoreline paths | `fixture_conditions.gd` |
| Fixture yielding; auto own goals | `fixture_scheduler.gd`; DR-20261203-03..04 |
| Stamina law: one carried condition | DR-20261203-05 |

## Remaining gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | UEFA live coefficients | DR-20261203-09; access, EPS and pots move with results; #1016–#1022 |
| 2 | Painted cup bracket tree | UX Cups "ahead"; `league_cup_bracket.gd` draws columns, not a tree |
| 3 | Native match hot loop | DR-20261123-02; GDScript |

Draw reveal is live (`league_cup_draw_sheet.gd`); wiki "Ahead" is stale.

## In flight (not ranked)

- Managerial job market: PR #1035; DR-20261203-06..07.
- Dutch pyramid + nacompetitie: PR #1038; DR-20261203-08.

## Next pick

**UEFA live coefficients** (DR-20261203-09; #1016) after the in-flight PRs land.

## Out of scope

- Club-manager career, tactics, VAR, referee bias, photoreal/3D:
  Match Out.
- Training, live data, mid-season seed refresh, development:
  Season Out; DR-20261128-25..30 (coefficient roll leaves this list:
  DR-20261203-09).
- Licensed data past ENG/ESP/GER/ITA; Serie C, Primera Federación,
  ITA Relegation: Out; DR-20261123-01..28-33, 28-18.
- UEFA FFP, Super Cup, live FX: Finances/Transfers/UEFA Out; DR-20261128-24..29.
- Cup replays, deep qualifying, away goals, further geography: Cups Out.
- Concussion subs, extra injury stoppage, penalty retakes
  (encroachment, keeper movement): Out; DR-20261122-05, 20261201-08.
- Match HUD under the non-match type rule: DR-20261124-03.
- Serious foul play, violent conduct: Fouls Out;
  `docs/fouls-constraints.md`.
- Dutch amateur drop series (Tweede Divisie): Season Out; DR-20261203-08.
