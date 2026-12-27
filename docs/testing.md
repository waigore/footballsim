# Testing

## Tiers

| Tier | When | Command / gate | Budget |
|------|------|----------------|--------|
| **1 (PR)** | Code/test path PRs | Impacted + **80% patch**; PR size caps; e2e smoke; UX VLM | tests **≤8 min**; smoke **≤4 min**; ux-vlm **≤12 min** |
| **2 (trunk)** | Every **4h** if `main` changed (+ manual) | Full suite, `--shard K/8`; **90%**; census; live catalogue UX VLM | shard **≤20 min**; gate **≤10 min**; UX **≤15 min** |

Tier 1 gate: `tests`/`e2e-smoke`/`ux-vlm`. Tier 2: sticky `ci-tier2`+`todo` skips elucidation.

## Impact selection

Tier 1 selects from the `class_name` + path graph ([`dep_graph.py`](../tools/ci/dep_graph.py), [`select_impacted_tests.py`](../tools/ci/select_impacted_tests.py)); tier 2 runs all.

- Suite edits run alone.
- Production `.gd` and `tests/support/*.gd` walk reverse edges to the first suite depth, stopping at allowlisted hubs.
- A hub ([`arch_test_hubs.toml`](../tools/arch/arch_test_hubs.toml)) pins ≤15 suites; internals inherit them. A 0-suite orphan without a hub, or >15 suites, fails closed.
- `--check-complete` fails any new 16th consumer.
- Hub pins are shrink-only; arch-lint enforces ≤400/25 and non-growing public methods. Target: <5 hubs.
- ≤15 suites/file, ≤80 suites/PR, ≤8 duration-packed shards (240 s test wall; [`suite_durations.json`](../tools/ci/suite_durations.json)), ≤150 s/suite, 8 min wall are gates; [`test_impact_map.gd`](../tests/test_impact_map.gd) pins invariants.
- [`run_test_shard.py`](../tools/ci/run_test_shard.py): 390 s shard / 480 s inline watchdog, names in-flight suites, exits 124.
- Bottom band: `tools/lint/lint_bottom_band.py` (`--self-test` + run) in `static-lints`; geometry in `tests/test_bottom_band.gd`.

## E2E smoke (tier 1)

`e2e-smoke` legs (**≤4 min**):

- [`tools/e2e/e2e_smoke.gd`](../tools/e2e/e2e_smoke.gd) — sim-only MUN v MCI (seed **1000**) to full time (0-0 ok); **≤130 s**.
- [`tools/e2e/all_leagues.gd`](../tools/e2e/all_leagues.gd) — all seed competitions (seed **1200**), **≥21** days; **≤180 s**.

## Tier-2 E2E

- [`tools/e2e/toi_august.gd`](../tools/e2e/toi_august.gd) — MUN + RMA, seed **60**, **`PL`+`LL`**, through August; **≤15 min**.
- [`tools/e2e/ui_playtest.gd`](../tools/e2e/ui_playtest.gd) — headless UI robot on desktop (`1600x900`, **1400**) and phone (`913x411` **1401**, `411x914` **1402**); fail-closed vs `screens.yaml`; **≤15 min**.
- [`tools/e2e/custom_clubs_e2e.gd`](../tools/e2e/custom_clubs_e2e.gd) — custom club over `ENG-ARS1`; search, reload, JSON edit (drift), JSON delete (block); **≤15 min**.
- [`tools/e2e/custom_competitions_e2e.gd`](../tools/e2e/custom_competitions_e2e.gd) — custom leagues via New League; rollover, drift; **≤15 min**.

## Poisson-agreement census (tier 2)

`playtests/census` plays fixed-seed matches (MCI v IPS, MCI v MCI), gating goal dispersion vs Poisson λ and **mean goals vs displayed xG**: **10% target**, **95% allowance** at n=32 (`CensusLib`; ≈±67%/±30%), **≤150 s** each. `census.yml` shards; `test_census_aggregate.gd` pools. Numbers: wiki poisson-model.

```bash
godot --headless --path . --import --quit
CENSUS_SHARDS=1 gd-tools test playtests/census/test_census_mci_bur.gd
CENSUS_SHARDS=1 gd-tools test playtests/census/test_census_mci_mci.gd
CENSUS_REQUIRE=1 gd-tools test playtests/census/test_census_aggregate.gd
```

## Local

```bash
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

Measured: `scripts/`, `scenes/`, `ui/`, `autoload/`.

| Excluded | Why |
|----------|-----|
| `tools/` | Dev probes, not player code (`gd-tools.toml`) |
| `scripts/view/pitch_view.gd`, league sheet paint | Rendered-frame paint; suite is headless (`# gd-tools: no cover`) |

`match` arms with a body need block form; a ternary in
`:=` needs a type.

## Speed rules

- Prefer pure fixtures; cache in `before_all`; one `PoissonModel` each.
- Negative shapes prune a restored snapshot; never mint a season inside a test.
- Use `TestScratch`; heavy suites `release()` after.
- Mint through `TestPristineSeasons` (per-process cache). Rollover shapes: tier-2 only.
- Keep PR suites ≤8 min (`--durations`), ≤150 s each; refresh baseline: `update_suite_durations.py`. Size gate: `lint_pr_size.py --estimate` (≤64 files / ≤2880 churn / ≤80 suites) — [pull-requests.md](pull-requests.md).
