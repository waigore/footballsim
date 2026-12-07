# Deferred

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, restarts | `scripts/sim/`; DR-20261126-12 |
| Added time; ET benches; injuries; bans | DR-20261122-03..30-05 |
| Live tactics + IFAB subs; shape-pass; woodwork; momentum | DR-20261122-02..05, 25-11 |
| Keeper nomination + stand-in; Law 12 hands | DR-20261201-06, 20261206-04 |
| Poisson / Dixon–Coles | `poisson_model.gd`; DR-20261122-04..28-21 |
| Pyramids: ENG, GER, ITA, NED; Spain LL4; France FL2 | DR-20261123-01..28-33, 20261206-03..05 |
| Treaty nationality; French barrage + cups | `french_ligue2_ladder.gd`; #1258, #1261 |
| Season saves; play-offs; relegation; filial | `league_spain_pyramid.gd`; DR-20261124-01..28-30, 20261206-03 |
| Chrome: system, Resume, hubs, `SKIP` | DR-20261124-07..28-05; 20261201-01..03-01 |
| Whistle, roundup, encyclopedia; club ids, UUIDs, cards | DR-20261125-04..30-10, 28-16..20 |
| Cups; pools; rail; draw; venues; cup-tied | DR-20261128-15..17, 28-36; 29-10; 30-07; 20261201-04; `test_league_cup_ui.gd` |
| Contracts, windows, deals, loans | 20261130-06..09 |
| Market AI; youth; god UX; sandbox; wars; arrears | DR-20261129-05..11; #450–#453, #473 |
| Registration; permits; FFP | DR-20261128-41..30-04; 20261201-02 |
| Constraint registry; amortisation; match-phase | DR-20261129-04 |
| Watched knockout; shootout | 20261130-02, 20261201-07..10 |
| Offside; handball; seven-player floor; abandon; forfeit; last-man; own goals | 20261201-03..05, 11..12, 20261203-13 |
| House yellow; per-league cut-offs | DR-20261129-12 |
| Managerial jobs: market, exits, patience, dugouts | `scripts/sim/jobs/`; DR-20261203-06..07, 20261202-01 |
| Weather paths; yielding; auto own goals | DR-20261203-02..04 |
| Stamina law; nation floors; held line | DR-20261203-05, 03-10, 03-12 |
| CONMEBOL cups; UEFA coefficients, qualifying, pots | DR-20261203-09, 20261204-01 |
| Global search: five entity types | `entity_search.gd`; DR-20261204-02 |
| One movement model; press, handoff, outlets; C-MOVE-05..10 | DR-20261205-01; #1183–#1184, #1196 |
| Day-by-day clock; `ADVANCE TO DATE` | #1101–#1168; DR-20261206-01 |
| Ball out coast; `FOLLOWED`; sub-stat blends | DR-20261205-02..04 |
| Dead ball taker, 9.15 m, one wait; HUD passes, foldable line | DR-20261206-02, 06 |

## Gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Native match hot loop | DR-20261123-02; GDScript |
| 2 | Jobs Tier C Alloy | block `A` only; no `tools/formal/jobs/`; unfiled |
| 3 | Cup page per-tie `WATCH` | bracket ties show `FOLLOWED`; played ties open reports |
| 4 | C-LINEUP-09 50% bottom, whole-family-out | 10% cap + 10-pt margin live; unfiled |

Footnotes: `C-MOVE-05..10` stay registry-deferred (#1149/#1152) until tier
promotion. The `ux/cups` roster lists `league_cup_bracket.gd`, so the bracket
tree reads live; the cup gap is per-tie `WATCH`.

## Next pick

Both open items are unfiled: **Jobs Tier C Alloy** is smallest
(`docs/jobs-constraints.md`); the **native hot loop** (`DR-20261123-02`) the
largest payoff.

## Out of scope

- Club-manager career, tactics, VAR, referee bias, photoreal/3D: Match Out.
- Training, live data, seed refresh, development, amateur drops, France LFP tiebreak: Season Out.
- Licensed data past eight nations; Club World Cup: Out.
- UEFA FFP, Super Cup, live FX: Finances/Transfers/UEFA Out.
- Cup replays, qualifying, away goals, geography: Cups Out.
- Concussion subs, injury stoppage, retakes; HUD: Out.
- Serious foul play, violent conduct: Fouls Out.
