# Deferred

Rules: [wiki](https://github.com/waigore/footballsim/wiki).

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, restarts | `scripts/sim/`; DR-20261126-12 |
| Added time; ET benches; injuries; bans | DR-20261122-03..30-05 |
| Live tactics + IFAB subs; shape-pass; woodwork; momentum | DR-20261122-02..05, 25-11 |
| Keeper nomination + stand-in | `keeper_nomination.gd`; DR-20261201-06 |
| Poisson / Dixon–Coles | `poisson_model.gd`; DR-20261122-04..28-21 |
| PL + ENG/ESP/GER/ITA/NED pyramids | `data/`; `dutch_*.gd`; DR-20261123-01..28-33 |
| Season saves; play-offs; relegation | `league_season.gd`; DR-20261124-01..26-17, 28-30 |
| Chrome: system, Resume, hubs, `SKIP` | DR-20261124-07..28-05; DR-20261201-01..03-01 |
| Whistle, roundup, encyclopedia; club ids, UUIDs, FC cards | DR-20261125-04..30-10, 28-16..20 |
| Cups + pools; rail; draw reveal; neutral venues; cup-tied | DR-20261128-15..17, 28-36; DR-20261129-10; DR-20261130-07; DR-20261201-04 |
| Contracts, windows, deals, loans | DR-20261130-06..09 |
| Market AI; youth; god UX; sandbox; wars; arrears | DR-20261129-05..11; #450–#453, #473 |
| Registration; permits; FFP sanctions | DR-20261128-41..30-04; DR-20261201-02 |
| Constraint registry; amortisation; match-phase | DR-20261129-04 |
| Watched knockout; shootout; added-time | DR-20261130-02, 20261201-07..10 |
| Offside; handball; seven-player floor; abandon; forfeit; last-man foul; own goals | DR-20261201-03..05, 11..12, 20261203-13 |
| House yellow; per-league cut-offs | DR-20261129-12 |
| Managerial jobs: market, exits, patience, dugout shapes | `scripts/sim/jobs/`; DR-20261203-06..07, 20261202-01 |
| Weather both paths; yielding; auto own goals | `fixture_conditions.gd`, `fixture_scheduler.gd`; DR-20261203-02..04 |
| Stamina law; nation floors; held line | DR-20261203-05, 03-10, 03-12 |
| CONMEBOL cups; UEFA live coefficients, qualifying, pots | `league_conmebol*.gd`; DR-20261203-09, 20261204-01 |
| Global search: five entity types | `entity_search.gd`; DR-20261204-02 |
| One movement model; press budget, handoff, outlets; escape, pockets, recycle | DR-20261205-01; #1183, #1184, #1196 |
| Day-by-day clock; `ADVANCE TO DATE` | #1101, #1168; DR-20261206-01 |
| Ball out coast; Today's Fixtures + `FOLLOWED`; live sub-stat blends | DR-20261205-02..04 |

## Remaining gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Spain tiers 3–4: wiki SoT → sim, data, UX | #1228, #1229–#1231 |
| 2 | France through Ligue 2: wiki SoT → data, sim, UX | #1233, #1234–#1236 |
| 3 | Painted cup bracket tree | bracket draws columns |
| 4 | Native match hot loop | DR-20261123-02; GDScript |
| 5 | Per-tie WATCH on the cup page | watch via Tonight/calendar |
| 6 | C-LINEUP-09 calibration targets | follow-up issue unfiled |

Footnotes: jobs Tier C waits on an Alloy model; `ux/cups` still marks the
draw reveal `Ahead` though `league_cup_draw_sheet.gd` paints it.

## Next pick

**Spain tiers 3–4 wiki SoT** (#1228) — gates the sim/data/UX subs.

## Out of scope

- Club-manager career, tactics, VAR, referee bias, photoreal/3D: Match Out.
- Training, live data, seed refresh, development, Dutch amateur drops: Season Out.
- Licensed data beyond the Spain 3–4 and France packs; Club World Cup: Out.
- UEFA FFP, Super Cup, live FX: Finances/Transfers/UEFA Out.
- Cup replays, deep qualifying, away goals, geography: Cups Out.
- Concussion subs, injury stoppage, retakes; match HUD: Out.
- Serious foul play, violent conduct: Fouls Out.
