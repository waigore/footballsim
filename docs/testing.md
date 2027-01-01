# Testing

## Tiers

| Tier | When | Command / gate | Budget |
|------|------|----------------|--------|
| **1 (PR)** | Code/test path PRs | Impacted + **80% patch**; PR size caps; e2e smoke; UX VLM | tests **≤8 min**; smoke **≤4 min**; ux-vlm **≤12 min** |
| **2 (trunk)** | Every **4h** if `main` changed (+ manual) | Full suite, duration-packed `K/12`; **90%**; census; live catalogue UX VLM | shard **≤20 min**; gate **≤10 min**; UX **≤15 min** |

Tier 1 gate: `tests` / `e2e-smoke` / `ux-vlm`. Tier 2: sticky `ci-tier2`+`todo`.

## Impact selection

Tier 1 selects suites from the `class_name` + path graph ([`dep_graph.py`](../tools/ci/dep_graph.py), [`select_impacted_tests.py`](../tools/ci/select_impacted_tests.py)); tier 2 all.

- Suite edits run alone.
- Production `.gd` and `tests/support/*.gd` walk reverse edges to the first suite depth, stopping at hubs.
- A hub ([`arch_test_hubs.toml`](../tools/arch/arch_test_hubs.toml)) pins ≤15 suites (internals inherit); a 0-suite orphan, >15 suites or new 16th consumer (`--check-complete`) fails closed.
- Hub pins shrink-only; arch-lint enforces ≤400/25 and non-growing methods.
- ≤15 suites/file, ≤80 suites/PR, 8 min wall are gates; [`test_impact_map.gd`](../tests/test_impact_map.gd) pins invariants.
- Shards: 1–12 from [`suite_durations.json`](../tools/ci/suite_durations.json) (4-worker alphabetical; 240 s test wall, 150 s suite ceiling, 30 s P75 fallback); watchdog 390/480/1020 s, timeout 124 in-flight suites; refresh via [`update_suite_durations.py`](../tools/ci/update_suite_durations.py).
- Bottom band: `tools/lint/lint_bottom_band.py` (`--self-test` + run) in `static-lints`; geometry in `tests/test_bottom_band.gd`.

## E2E smoke (tier 1)

`e2e-smoke` legs (**≤4 min**):

- [`tools/e2e/e2e_smoke.gd`](../tools/e2e/e2e_smoke.gd) — sim-only MUN v MCI (seed **1000**) to full time (0-0 ok); **≤130 s**.
- [`tools/e2e/all_leagues.gd`](../tools/e2e/all_leagues.gd) — all seed competitions (seed **1200**), **≥21** days; **≤180 s**.

## Tier-2 E2E

- [`tools/e2e/toi_august.gd`](../tools/e2e/toi_august.gd) — MUN+RMA, seed **60**, `PL`+`LL`, August; **≤15 min**.
- [`tools/e2e/ui_playtest.gd`](../tools/e2e/ui_playtest.gd) — headless UI robot desktop (`1600x900`, **1400**) and phone (`913x411` **1401**, `411x914` **1402**) at `1x`/`2x`; fail-closed vs `screens.yaml`; **≤15 min**.
- [`tools/e2e/custom_clubs_e2e.gd`](../tools/e2e/custom_clubs_e2e.gd) — custom club over `ENG-ARS1`; reload, JSON edit/delete; **≤15 min**.
- [`tools/e2e/custom_competitions_e2e.gd`](../tools/e2e/custom_competitions_e2e.gd) — custom leagues via New League; rollover, drift; **≤15 min**.

## Layout geometry audit

Layout rules run in `ux-vlm` (desktop `1x`/`2x`; phone portrait `--audit-only`), Tier-2 `ux-vlm-catalogue` (desktop `1x`/`2x`) and `ui-playtest-e2e` (three viewports, `1x`/`2x`). Shrink-only [`known_findings.json`](../tools/e2e/ui_robot/known_findings.json); new or stale rows fail.

```bash
godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- \
  --theme=ux_catalogue_shots --screens=<id> --audit-only
```

## Poisson-agreement census (tier 2)

`playtests/census` plays fixed-seed full matches (MCI v IPS, MCI v MCI) and gates goal dispersion vs Poisson λ and **mean goals vs mean displayed xG**. Each is a **10% target** with two-sided **95% allowance** at n=32 (`CensusLib`; ≈±67%/±30%), **≤150 s** per match. `census.yml` shards; `test_census_aggregate.gd` pools both; numbers: wiki poisson-model.

```bash
godot --headless --path . --import --quit
CENSUS_SHARDS=1 gd-tools test playtests/census/test_census_mci_bur.gd
CENSUS_SHARDS=1 gd-tools test playtests/census/test_census_mci_mci.gd
CENSUS_REQUIRE=1 gd-tools test playtests/census/test_census_aggregate.gd
```

## Local

```bash
python tools/ci/check_gd_tools_version.py
python tools/ci/select_impacted_tests.py --check-complete
python tools/ci/select_impacted_tests.py --base origin/main --print-command
gd-tools test --coverage --timeout 240 --parallel 4 $(
  python tools/ci/select_impacted_tests.py --base origin/main
)
gd-tools coverage diff --patch --base origin/main --patch-fail-under 80
godot --headless --path . --script res://tools/e2e/e2e_smoke.gd
godot --headless --path . --script res://tools/e2e/all_leagues.gd
godot --headless --path . --script res://tools/e2e/ui_playtest.gd
godot --headless --path . --script res://tools/e2e/custom_clubs_e2e.gd
godot --headless --path . --script res://tools/e2e/custom_competitions_e2e.gd
```

## Coverage scope

Measured: `scripts/`, `scenes/`, `ui/`, `autoload/`. Excluded: `tools/` (dev probes, `gd-tools.toml`) and rendered-frame paint (`scripts/view/pitch_view.gd`, league sheet; headless `# gd-tools: no cover`).

`match` arms with a body need block form; `:=` ternaries need a type.

## Speed rules

- Pure fixtures; cache in `before_all`; one `PoissonModel` per fixture.
- Negative shapes prune a restored snapshot; never mint a season inside a test.
- Point save/cache at `TestScratch`; heavy suites `release()` in `after_all`; mint via `TestPristineSeasons`.
- Keep PR suites under 8 min. Size gate: `lint_pr_size.py --estimate` (≤64 files / ≤2880 churn / ≤80 suites) — [pull-requests.md](pull-requests.md).
