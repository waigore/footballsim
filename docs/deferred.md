# Deferred

Refresh via
[`audit-deferred-agent`](../.agents/skills/audit-deferred-agent/SKILL.md).
Rules: [wiki](https://github.com/waigore/footballsim/wiki).

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, open play, restarts, ET/pens | `scripts/sim/`; DR-20261126-12 |
| Added time; ET benches; injuries; bans | DR-20261122-03 / 28-34 / 29-01 / 29-03; [#492](https://github.com/waigore/footballsim/issues/492) |
| Live tactics + IFAB substitutions | DR-20261122-05; MatchAI |
| Poisson / Dixon–Coles; λ envelope; finishing | `poisson_model.gd`; DR-20261122-04 / 24-08 / 25-19 / 26-07/08 / 28-21 |
| PL + ENG/ESP/GER/ITA pyramid pairs | `data/`; `league_segunda.gd`; DR-20261123-01 / 13 / 17 / 18 / 28-33 |
| Season saves; multi-league; play-offs; Relegation | `league_season.gd`; DR-20261124-01 / 06 / 26-10 / 14 / 17 |
| System sheet; report packs; non-match type scale | DR-20261124-07 / 04 / 03 |
| Live `tempo`; woodwork; interceptions; momentum | DR-20261122-02 / 25-01 / 02 |
| Whistle goals; roundup; encyclopedia; ToI Watch | DR-20261125-04 / 07 / 08 / 09 |
| Shape-pass; hubs; match billing; phone tap; `SKIP` | DR-20261125-11 / 26-01 / 26-06 / 28-02 / 03 / 05 |
| Club ids; player UUIDs; assists; FC cards | DR-20261128-16 / 19 / 20; `fc_ratings.gd` |
| Domestic cups + season-two pools | DR-20261128-17 / 22 / 36; [#455](https://github.com/waigore/footballsim/issues/455)–[#506](https://github.com/waigore/footballsim/issues/506) |
| UEFA sim/hub; season-two pots; UEFA lists | DR-20261128-15 / 35 / 38; [#481](https://github.com/waigore/footballsim/issues/481) |
| Multi-season settle, archive, age/retire | DR-20261128-30; [#440](https://github.com/waigore/footballsim/issues/440) |
| Contracts, windows, money, deals, loans | [#441](https://github.com/waigore/footballsim/issues/441)–[#447](https://github.com/waigore/footballsim/issues/447) |
| Market AI; youth; news; god UX; sandbox | [#450](https://github.com/waigore/footballsim/issues/450)–[#453](https://github.com/waigore/footballsim/issues/453), [#473](https://github.com/waigore/footballsim/issues/473) |
| Registration; permits; abstract FFP; U21 freeze | DR-20261128-41 / 42 / 29-02; [#448](https://github.com/waigore/footballsim/issues/448)–[#449](https://github.com/waigore/footballsim/issues/449) |
| Moves across encyclopedia / XI / ledger | [#454](https://github.com/waigore/footballsim/issues/454); [#581](https://github.com/waigore/footballsim/pull/581) |
| Constraint registry; multi-season amortisation | DR-20261129-04; [#587](https://github.com/waigore/footballsim/issues/587)–[#588](https://github.com/waigore/footballsim/issues/588) |
| Cup-tied eligibility (FA/EFL two-club, UEFA pool) | [#622](https://github.com/waigore/footballsim/issues/622) |
| Bidding wars; hub; war sheet; news | DR-20261129-05; `market_wars.gd`; [#613](https://github.com/waigore/footballsim/issues/613); [#626](https://github.com/waigore/footballsim/pull/626) |
| Wage-budget gate; IN ARREARS refuse | [#598](https://github.com/waigore/footballsim/issues/598); [#599](https://github.com/waigore/footballsim/issues/599) |
| Prize by competition; C-PRIZE A/B/C | DR-20261129-08 / 11; `market_prize.gd`; [#597](https://github.com/waigore/footballsim/issues/597); [#639](https://github.com/waigore/footballsim/pull/639)/[#661](https://github.com/waigore/footballsim/pull/661) |

## Remaining gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Native match hot loop | DR-20261123-02; tick still GDScript |

## Next pick

**Native match hot loop** ([DR-20261123-02](https://github.com/waigore/footballsim/wiki/dr-20261123-02)).

## Out of scope / blocked

| Item | Why |
|------|-----|
| Club-manager career; player tactics | Product non-goal; Match playable-slice Out |
| Training, live data, mid-season seed refresh | Season Out of scope (v1); DR-20261128-25 / 30 |
| VAR; weather; referee outcome bias | Match playable-slice Out |
| Concussion subs; extra injury stoppage | Substitutions Out; DR-20261122-05 |
| Licensed data beyond ENG/ESP/GER/ITA | Non-goals; DR-20261123-01 / 28-15 / 28-18 / 28-33 (stubs OK) |
| Match HUD under non-match type rule | DR-20261124-03 |
| Photoreal / 3D primary | requirements Non-goals |
| Serie C; Primera Federación; ITA Relegation | Season Out of scope |
| UEFA FFP; live FX; development; coefficient roll | Finances/Transfers/UEFA Out; DR-20261128-24 / 25 / 29 |
