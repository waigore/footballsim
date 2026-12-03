# Deferred

Rules: [wiki](https://github.com/waigore/footballsim/wiki).

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, open play, restarts, ET/pens | `scripts/sim/`; DR-20261126-12 |
| Added time; ET benches; injuries; bans; re-scope | DR-20261122-03..30-05; #492/#721 |
| Live tactics + IFAB substitutions | DR-20261122-05 |
| Keeper nomination + stand-in | `keeper_nomination.gd`; DR-20261201-06; #792/#876 |
| Poisson / Dixon–Coles; λ envelope; finishing | `poisson_model.gd`; DR-20261122-04..28-21 |
| PL + ENG/ESP/GER/ITA pyramids | `data/`; DR-20261123-01..28-33 |
| Season saves; multi-league; play-offs; Relegation | `league_season.gd`; DR-20261124-01..26-17 |
| Chrome: system, Resume Season, hubs, phone, `SKIP`, rhythm | DR-20261124-07..28-05; DR-20261201-01..03-01; #805/#960/#984–#990 |
| Live `tempo`; shape-pass; woodwork; interceptions; momentum | DR-20261122-02..25-11 |
| Whistle; roundup; encyclopedia; ToI; goal clips | DR-20261125-04..30-10; #753/#780–#784 |
| Club ids; UUIDs; assists; FC cards; moves | DR-20261128-16..20; #454/#581 |
| Cups + pools; rail; draw reveal; FA Cup first-drawn | DR-20261128-17..36; DR-20261201-04; #455–#850 |
| Neutral cup venues, no home edge; UEFA sim/hub, pots, lists, List A reopen | `match_venue.gd`; DR-20261128-15..38; DR-20261130-07; C-KO-05..07; #455–#850 |
| Live UEFA coefficients, access roll, EPS, title holders | DR-20261203-09; C-UEFA-01..09; #1016–#1022 |
| Multi-season settle, archive, age/retire | DR-20261128-30; #440 |
| Contracts, windows, money, deals, loans, clearance | #441–#447; DR-20261130-06..09 |
| Market AI; youth; news; god UX; sandbox | #450–#453, #473 |
| Registration; permits; repair; FFP sanctions; U21 | DR-20261128-41..30-04; DR-20261201-02; #713/#677/#775 |
| Constraint registry; amortisation; season + match-phase | DR-20261129-04; #587–#832 |
| Offside law + box handball; penalty mark; C-PHASE-07..11, C-HANDBALL-01..03 | DR-20261201-03..05; #806/#825/#846 |
| Cup-tied + oracle; cup AUTO cards / availability | #622; DR-20261129-10; #851/#857 |
| Wars; wage; arrears; prize + C-PRIZE | DR-20261129-05..11; #597–#599 |
| House yellow; per-league cut-offs | DR-20261129-12; #660; #704 |
| Watched knockout; shootout + takers oracle | DR-20261130-02; #702; #848/#854 |
| Added-time catalog; Law 14 penalty period; calendar-day healing; clip re-enactment | DR-20261201-07..10; #812/#837/#878/#885 |
| Seven-player floor; abandon; forfeit; last-man foul geometry | DR-20261201-11..12; #856/#865/#893/#894 |
| Manager preferred shapes; matchday shape choice | DR-20261202-01; #958 |
| Weather conditions; both scoreline paths agree | `fixture_conditions.gd`; #963 |
| Fixture yielding to fixed dates; auto own goals | `fixture_scheduler.gd`; DR-20261203-03..04; #936/#985/#994/#1000 |
| Stamina law: one carried condition | DR-20261203-05; #965/#1002 |

## Remaining gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Painted cup bracket tree | UX Cups "ahead" |
| 2 | Native match hot loop | DR-20261123-02; GDScript |

Draw reveal is live (`league_cup_draw_sheet.gd`); wiki "Ahead" is stale.

## Next pick

**Painted cup bracket tree.**

## Out of scope

- Club-manager career, tactics, VAR, referee bias, photoreal/3D:
  Match Out.
- Training, live data, mid-season seed refresh, development: Season Out;
  DR-20261128-25..30.
- Concussion subs, extra injury stoppage: Substitutions Out; DR-20261122-05.
- Licensed data past ENG/ESP/GER/ITA: DR-20261123-01..28-33.
- Serie C, Primera Federación, ITA Relegation: Season Out.
- UEFA FFP, Super Cup, live FX: Finances/Transfers/UEFA Out; DR-20261128-24..29.
- Cup replays, deep qualifying, away goals, further geography: Cups Out.
- Penalty retakes (encroachment, keeper movement): Restarts Out;
  DR-20261201-08.
- Match HUD under the non-match type rule: DR-20261124-03.
