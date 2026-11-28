# Deferred

Refresh via
[`audit-deferred-agent`](../.agents/skills/audit-deferred-agent/SKILL.md).
Rules: [wiki](https://github.com/waigore/footballsim/wiki).

## Already live

| Area | Locus |
|------|-------|
| Match lifecycle, open play, restarts, ET/pens | `scripts/sim/`; DR-20261126-12 |
| Added time, injuries, handball, bans | DR-20261122-03; DR-20261128-34; [#492](https://github.com/waigore/footballsim/issues/492) |
| Live tactics + IFAB substitutions | DR-20261122-05; MatchAI |
| Poisson / Dixon–Coles; λ envelope; finishing | `poisson_model.gd`; DR-20261122-04 / 24-08 / 25-19 / 26-07/08 / 28-21 |
| PL + ENG/ESP/GER/ITA pyramid pairs | `data/`; `league_segunda.gd`; DR-20261123-01 / 13 / 17 / 18 / 28-33; [#496](https://github.com/waigore/footballsim/issues/496) |
| Season saves; multi-league; play-offs; Relegation | `league_season.gd`; DR-20261124-01 / 06 / 26-10 / 14 / 17 |
| System sheet; report packs; non-match type scale | DR-20261124-07 / 04 / 03 |
| Live `tempo`; woodwork; interceptions; momentum | DR-20261122-02 / 25-01 / 02 |
| Whistle goals; roundup; encyclopedia; ToI Watch | DR-20261125-04 / 07 / 08 / 09 |
| Shape-pass; hubs; match billing; phone tap; `SKIP` | DR-20261125-11 / 26-01 / 26-06 / 28-02 / 03 / 05 |
| Club ids; player UUIDs; assists; FC cards | DR-20261128-16 / 19 / 20; `fc_ratings.gd` |
| Domestic cups + season-two pools | DR-20261128-17 / 22 / 36; [#455](https://github.com/waigore/footballsim/issues/455)–[#506](https://github.com/waigore/footballsim/issues/506) |
| UEFA sim/hub; season-two pots; UEFA lists | DR-20261128-15 / 35 / 38; `squad_list.gd`; [#481](https://github.com/waigore/footballsim/issues/481), [#543](https://github.com/waigore/footballsim/pull/543) |
| Multi-season settle, archive, age/retire | DR-20261128-30; [#440](https://github.com/waigore/footballsim/issues/440) |
| Contracts, windows, money; FFP headroom | [#441](https://github.com/waigore/footballsim/issues/441)–[#443](https://github.com/waigore/footballsim/issues/443) |
| Deal engine; loans, clauses, clearance | [#444](https://github.com/waigore/footballsim/issues/444)–[#447](https://github.com/waigore/footballsim/issues/447) |
| Market AI; youth; news; god UX; sandbox | [#450](https://github.com/waigore/footballsim/issues/450)–[#453](https://github.com/waigore/footballsim/issues/453), [#473](https://github.com/waigore/footballsim/issues/473), [#548](https://github.com/waigore/footballsim/pull/548), [#553](https://github.com/waigore/footballsim/pull/553); DR-20261128-31 / 40 |

## Remaining gaps (impact order)

| Rank | Gap | Notes |
|------|-----|-------|
| 1 | Domestic registration | Homegrown, permits, non-EU / Italy — [#448](https://github.com/waigore/footballsim/issues/448); UEFA list live; [#563](https://github.com/waigore/footballsim/pull/563) |
| 2 | Abstract FFP | Embargo + `season_penalty`; headroom live — [#449](https://github.com/waigore/footballsim/issues/449); [#563](https://github.com/waigore/footballsim/pull/563) |
| 3 | Moves across encyclopedia / XI / ledger | Mid-season attribution — [#454](https://github.com/waigore/footballsim/issues/454) |
| 4 | Native match hot loop | DR-20261123-02 under 120 s; tick still GDScript |
| 5 | Cup-tied eligibility | Wiki deferred; needs domestic registration |

## Next pick

**Domestic registration, homegrown and permits** ([#448](https://github.com/waigore/footballsim/issues/448); parent [#438](https://github.com/waigore/footballsim/issues/438)).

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
| UEFA FFP; live FX; player development | Finances/Transfers Out; DR-20261128-24 / 25 / 29 |
