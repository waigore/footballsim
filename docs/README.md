# Docs

Index for product and process docs. Agent entry: [`../AGENTS.md`](../AGENTS.md).

Every Markdown file at the repo root and under `docs/` must stay **≤ 500 words** (fenced code excluded). Lint: `python tools/lint/lint_docs_words.py` (CI job `docs-lint`).

## Product

| Doc | Purpose |
|-----|---------|
| [Simulation rules (wiki)](https://github.com/waigore/footballsim/wiki) | Mechanics source of truth |
| [requirements.md](requirements.md) | Pillars P1–P5 (`REQ-*`) |
| [DR-20261128-37](https://github.com/waigore/footballsim/wiki/dr-20261128-37) | UI architecture: Controls, bus, one Theme, canvas budget (P1/P3) |
| [DR-20261128-39](https://github.com/waigore/footballsim/wiki/dr-20261128-39) | Sim packages: folder map, one-way DAG, season bridge (P3) |
| [rubric.md](rubric.md) | Evaluation gate (`RUB-*`) |
| [deferred.md](deferred.md) | Deferred gaps ranked by impact |
| [data.md](data.md) | PL snapshot: seed, cache versioning, refresh tool |
| [jobs.md](jobs.md) | Managerial job market: seat, exits, careers, JOBS hub |

## Process

| Doc | Purpose |
|-----|---------|
| [pull-requests.md](pull-requests.md) | PR rules: `gh`, required checks, merge |
| [testing.md](testing.md) | Test + e2e budgets (≤8 min / ≤4 min) |
| [market-sim.md](market-sim.md) | Market sandbox: one verb, one subsystem, headless |
| [market-constraints.md](market-constraints.md) | Predicate registry + checker |
| [jobs-constraints.md](jobs-constraints.md) | Jobs predicate registry + checker |
| [development-constraints.md](development-constraints.md) | Development predicate registry + checker |
| [lineup-constraints.md](lineup-constraints.md) | Lineup XI predicate registry + checker |
| [constraints-registry.md](constraints-registry.md) | One schema, ownership map, shared checker, dispatch |
| [rollover-constraints.md](rollover-constraints.md) | Season boundary predicates + step trace |
| [substitutions-constraints.md](substitutions-constraints.md) | Bench, change and window predicates |
| [fixtures-constraints.md](fixtures-constraints.md) | Fixture key and date integrity |
| [friendlies-constraints.md](friendlies-constraints.md) | Pre-season friendlies: tie band, calendar safety, non-effects and cup formats |
| [availability-constraints.md](availability-constraints.md) | Suspensions, injuries, OUT list, boundary predicate registry + checker |
| [match-report-constraints.md](match-report-constraints.md) | AUTO report predicate registry + checker |
| [storyline-constraints.md](storyline-constraints.md) | Storyline predicate registry + checker |
| [interest-constraints.md](interest-constraints.md) | Teams of Interest across leagues, cups and UEFA |
| [knockout-constraints.md](knockout-constraints.md) | Watched knockout decider predicate registry + checker |
| [match-phase-constraints.md](match-phase-constraints.md) | Match phase, restart, score and offside predicate registry + checker |
| [match-contact-constraints.md](match-contact-constraints.md) | Save and block stretch contact, rebound origin and price boundary |
| [match-shape-constraints.md](match-shape-constraints.md) | Held defensive line, press budget and cover predicate registry + checker |
| [handball-constraints.md](handball-constraints.md) | Handball booking, penalty mark and keeper exemption predicate registry + checker |
| [fouls-constraints.md](fouls-constraints.md) | Last-man (DOGSO) geometry, card and restart predicate registry + checker |
| [added-time-constraints.md](added-time-constraints.md) | Post-2022 added-time credit catalog predicate registry + checker |
| [conditions-constraints.md](conditions-constraints.md) | Fixture weather + modifier resolver shared by both scoreline paths |
| [android-debug.md](android-debug.md) | Debug APK via PR into `android-debug` |
| [ios-debug.md](ios-debug.md) | Debug IPA via PR into `ios-debug` |
| [debug-mode.md](debug-mode.md) | In-game debug mode: capture, match trace, bridge |
| [profiling.md](profiling.md) | Hot CPU profiling: scenarios, backends, before/after diff |
| [custom-clubs.md](custom-clubs.md) | Custom club CLI and recreatable club recipe scripts |
| [orc-daemon.md](orc-daemon.md) | Orc daemon host setup: `agy` login under systemd |
| [skills.md](skills.md) | Project skills; Cursor/OpenCode/Grok facades; Hermes via `.agents` |
