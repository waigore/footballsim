# Deferred

Refresh via
[`audit-deferred-agent`](../.agents/skills/audit-deferred-agent/SKILL.md).
Rules: [wiki](https://github.com/waigore/footballsim/wiki).

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, open play, restarts, ET/pens | `scripts/sim/`; DR-20261126-12 |
| Added time; ET benches; injuries; bans | DR-20261122-03 / 28-34 / 29-01 / 29-03; #492 |
| Live tactics + IFAB substitutions | DR-20261122-05 |
| Poisson / Dixon–Coles; λ envelope; finishing | `poisson_model.gd`; DR-20261122-04 / 24-08 / 25-19 / 26-07/08 / 28-21 |
| PL + ENG/ESP/GER/ITA pyramid pairs | `data/`; DR-20261123-01 / 13 / 17 / 18 / 28-33 |
| Season saves; multi-league; play-offs; Relegation | `league_season.gd`; DR-20261124-01 / 06 / 26-10 / 14 / 17 |
| System sheet; report packs; type scale | DR-20261124-07 / 04 / 03 |
| Live `tempo`; woodwork; interceptions; momentum | DR-20261122-02 / 25-01 / 02 |
| Whistle; roundup; encyclopedia; ToI cup/UEFA | DR-20261125-04 / 07–09; DR-20261130-01; #753 |
| Shape-pass; hubs; billing; phone tap; `SKIP` | DR-20261125-11 / 26-01 / 26-06 / 28-02 / 03 / 05 |
| Club ids; player UUIDs; assists; FC cards | DR-20261128-16 / 19 / 20 |
| Domestic cups + pools; bracket/draw | DR-20261128-17 / 22 / 36; #455–#506 |
| UEFA sim/hub; pots; UEFA lists | DR-20261128-15 / 35 / 38; #481 |
| Multi-season settle, archive, age/retire | DR-20261128-30; #440 |
| Contracts, windows, money, deals, loans | #441–#447 |
| Market AI; youth; news; god UX; sandbox | #450–#453, #473 |
| Registration; permits; FFP; U21 freeze | DR-20261128-41 / 42 / 29-02; #448–#449 |
| Moves across encyclopedia / XI / ledger | #454; #581 |
| Constraint registry; amortisation | DR-20261129-04; #587–#588 |
| Cup-tied; cup AUTO cards / availability | #622; DR-20261129-10 |
| Wars; wage; arrears; prize + C-PRIZE | DR-20261129-05–11; #597–#599 |
| Season constraint domains + ownership | #670–#676; #696/#700/#701 |
| House yellow; per-league cut-offs | DR-20261129-12; #660; #704 |

## Remaining gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Watched knockout owns the result | DR-20261130-02; #702; `record_engine` re-draws ET/pens |
| 2 | Native match hot loop | DR-20261123-02; GDScript tick |

## Next pick

**Watched knockout owns the result** (DR-20261130-02; #702).

## Out of scope / blocked

| Item | Why |
|------|-----|
| Club-manager career; player tactics | Non-goal; Match |
| Training, live data, mid-season seed refresh | Season Out; DR-20261128-25 / 30 |
| VAR; weather; referee outcome bias | Match |
| Concussion subs; extra injury stoppage | Substitutions Out; DR-20261122-05 |
| Licensed data beyond ENG/ESP/GER/ITA | Non-goals; DR-20261123-01 / 28-15 / 28-18 / 28-33 (stubs OK) |
| Match HUD under non-match type rule | DR-20261124-03 |
| Photoreal / 3D primary | requirements Non-goals |
| Serie C; Primera Federación; ITA Relegation | Season Out |
| UEFA FFP; Super Cup; live FX; development; coefficient roll | Finances/Transfers/UEFA Out; DR-20261128-24 / 25 / 29 |
| Cup replays; deep qualifying; away goals | Domestic cups Out |
