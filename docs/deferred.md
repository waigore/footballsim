# Deferred

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, restarts; added time; benches; injuries; bans | DR-20261126-12; 20261122-03..30-05 |
| Live tactics; IFAB subs; keeper hands; Law 12; dugout poll; sub floors; goal-kick clear | DR-20261122-02..05, 25-11; 20261201-06, 20261206-04; 20261214-01..03 |
| Poisson / Dixon–Coles | DR-20261122-04..28-21 |
| Pyramids: ENG, GER, ITA, NED, ESP, FRA, POR, BEL, SCO; filial law | DR-20261123-01..28-33, 20261206-03..05, 20261208-06; #1363; #1383; #1485 |
| Treaty nationality; French barrage; season saves; relegation | #1258, #1261; DR-20261124-01..28-30 |
| Chrome; whistle; roundup; encyclopedia; ids, UUIDs, FC cards | DR-20261124-07..28-05; 20261125-04..30-10, 28-16..20 |
| Cups; pools; draw; neutral venues; cup-tied | DR-20261128-15..17, 28-36; 29-10; 30-07; 20261201-04 |
| Contracts, windows, deals, loans; market AI; entity doors; youth | 20261130-06..09; DR-20261129-05..11, 20261208-01..02 |
| Registration; permits; FFP; registry; match-phase | DR-20261128-41..30-04; 20261201-02; 20261129-04 |
| Watched knockout; shootout; offside; handball; floor; abandon; own goals | 20261130-02, 20261201-03..05, 11..12, 20261203-13 |
| House yellow; managerial jobs; weather; stamina; nation floors | DR-20261129-12; 20261203-02..07, 03-10, 03-12 |
| CONMEBOL cups; UEFA coefficients, qualifying, pots | DR-20261203-09, 20261204-01 |
| Global search; one movement model; day-by-day clock | DR-20261204-02; 20261205-01; 20261206-01 |
| Ball out coast; `FOLLOWED`; sub-stat blends; dead ball; HUD passes | DR-20261205-02..04; 20261206-02, 06 |
| Player development: curves, academies, promotion, grades, formal A+B+C; wiki + DR | #1357–#1362, #1451; DR-20261208-07 |
| Players of Interest: shortlist, form, panel, hub pin, wiki/DR, formal | #1377–#1382; DR-20261209-01; `league_player_interest_*`, `player_form.gd` |
| Teams of Interest: Auto advance, news, alerts; Watch opt-out | #1645–#1652, #1705; `C-INT-*` |
| Save/block stretch contact + rebound; match-contact formal | #1711; `match_contact*`, open-play |

## Gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Native match hot loop | DR-20261123-02; DR-20261125-11 |
| 2 | Jobs Tier C Alloy | `docs/jobs-constraints.md`; unfiled |
| 3 | Cup page per-tie `WATCH` | `FOLLOWED` on ties is read-only |
| 4 | C-LINEUP-09 50% bottom, whole-family-out | 10% cap + margin live; unfiled |

Footnotes: `C-MOVE-05..10` stay registry-deferred after the hills evaluator
and positional-play issues closed (#1149/#1152), pending tier promotion. Cup
gap is per-tie `WATCH` (cup cards only paint `FOLLOWED`). France, Portugal,
Belgium and Scotland keep house tiebreak and yellow table. DR-20261128-25 is
superseded by DR-20261208-07; development Tiers A+B+C are live. Jobs Tier C
Alloy and the lineup 50%/family calibration stay unfiled.

## Next pick

**Native match hot loop (DR-20261125-11).**

## Out of scope

- Club-manager career, tactics, VAR, referee bias, photoreal/3D: Match Out.
- Training, live data, seed refresh, amateur drops: Season Out.
- Licensed data: eleven nations ship; the Portuguese third tier, Belgian
  national division and Scottish League One/Two/Highland/Lowland are cup stubs
  only, and Scotland plays no Super Cup. Club World Cup: Out.
- UEFA FFP, Super Cup, live FX: Finances/Transfers/UEFA Out.
- Cup replays, qualifying, away goals, geography: Cups Out.
- Concussion subs, injury stoppage, retakes; HUD: Out.
- Serious foul play, violent conduct: Fouls Out.
