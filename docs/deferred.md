# Deferred

Rules: [wiki](https://github.com/waigore/footballsim/wiki).

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, open play, restarts | `scripts/sim/`; DR-20261126-12 |
| Added time; ET benches; injuries; bans; re-scope | DR-20261122-03..30-05 |
| Live tactics + IFAB subs; tempo; shape-pass; woodwork; momentum | DR-20261122-02..05, 25-11 |
| Keeper nomination + stand-in | `keeper_nomination.gd`; DR-20261201-06 |
| Poisson / Dixon–Coles; λ envelope; finishing | `poisson_model.gd`; DR-20261122-04..28-21 |
| PL + ENG/ESP/GER/ITA/NED pyramids | `data/`; `dutch_*.gd`; DR-20261123-01..28-33, 03-08 |
| Season saves; play-offs; relegation | `league_season.gd`; DR-20261124-01..26-17, 28-30 |
| Chrome: system, Resume, hubs, phone, `SKIP`, rhythm; name bands | DR-20261124-07..28-05; DR-20261201-01..03-01, 03-11 |
| Whistle; roundup; encyclopedia; ToI; clips | DR-20261125-04..30-10 |
| Club ids; UUIDs; assists; FC cards; moves | DR-20261128-16..20 |
| Cups + pools; rail; draw reveal; neutral venues; cup-tied; AUTO cards | DR-20261128-15..17, 28-36; DR-20261129-10; DR-20261130-07; DR-20261201-04 |
| Contracts, windows, deals, loans, clearance | DR-20261130-06..09 |
| Market AI; youth; news; god UX; sandbox; wars; wage; arrears; prize | DR-20261129-05..11; #450–#453, #473 |
| Registration; permits; repair; FFP sanctions; U21 | DR-20261128-41..30-04; DR-20261201-02 |
| Constraint registry; amortisation; season + match-phase | DR-20261129-04 |
| Watched knockout; shootout + takers; added-time catalog; healing; clips | DR-20261130-02, 20261201-07..10 |
| Offside; handball; penalty mark; seven-player floor; abandon; forfeit; last-man foul; last-touch own goals | DR-20261201-03..05, 11..12, 20261203-13; C-PHASE-07..11, C-HANDBALL-01..03 |
| House yellow; per-league cut-offs | DR-20261129-12 |
| Managerial jobs: market, exits, board patience, dugout shapes | `scripts/sim/jobs/`; DR-20261203-06..07, 20261202-01 |
| Weather on both scoreline paths; fixture yielding; auto own goals | `fixture_conditions.gd`, `fixture_scheduler.gd`; DR-20261203-02..04 |
| Stamina law; nation floors; held line | DR-20261203-05, 03-10, 03-12 |
| South America: Brazil/Argentina cups, CONMEBOL | `league_conmebol*.gd`; DR-20261204-01 |
| UEFA live coefficients; qualifying draws; live pots | DR-20261203-09 |
| Global search: five entity types, four bands | `entity_search.gd`; DR-20261204-02 |
| One movement model both sides: block, run budget, rest-defence, runs | `MatchMovementParams`; DR-20261205-01 |

## Remaining gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Painted cup bracket tree | UX Cups "ahead"; bracket draws columns |
| 2 | Native match hot loop | DR-20261123-02; GDScript |

Wiki drift: ux/cups still marks the draw reveal Ahead;
`league_cup_draw_sheet.gd` paints it, and `season_rollover.gd` settles
the coefficient roll. Blocked, unranked: C-MOVE-05..10 (windowed bands)
wait on the frozen in-repo hills evaluator (DR-20261205-01, #1149).

## Next pick

**Painted cup bracket tree** — columns, not a tree (`league_cup_bracket.gd`).

## Out of scope

- Club-manager career, tactics, VAR, referee bias, photoreal/3D: Match Out.
- Training, live data, mid-season seed refresh, development, the Dutch amateur
  drop series: Season Out (DR-20261128-25..30, 20261203-08).
- Licensed data past the seven shipped nations; Club World Cup: Out;
  DR-20261123-01..28-33, 28-18, 20261204-01.
- UEFA FFP, Super Cup, live FX: Finances/Transfers/UEFA Out; DR-20261128-24..29.
- Cup replays, deep qualifying, away goals, further geography: Cups Out.
- Concussion subs, extra injury stoppage, penalty retakes; match HUD under
  the non-match rule: Out; DR-20261122-05, 20261201-08, 20261124-03.
- Serious foul play, violent conduct: Fouls Out.
