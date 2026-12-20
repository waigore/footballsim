# Testing

## Tiers

| Tier | When | Command / gate | Budget |
|------|------|----------------|--------|
| **1 (PR)** | Code/test path PRs | Impacted + **80% patch**; PR size caps; e2e smoke; UX VLM | tests **≤8 min**; smoke **≤4 min**; ux-vlm **≤12 min** |
| **2 (trunk)** | Every **8h** on `main` (+ manual) | Full suite, `--shard K/4`; **90%**; census; live catalogue UX VLM | shard **≤20 min**; gate **≤10 min**; UX **≤15 min** |

Tier 1 gate: `tests` / `e2e-smoke` / `ux-vlm`. Tier 2: sticky `ci-tier2`+`todo`.

## Impact selection

Tier 1 selects suites from the `class_name` + path graph ([`dep_graph.py`](../tools/ci/dep_graph.py), [`select_impacted_tests.py`](../tools/ci/select_impacted_tests.py)); tier 2 runs all.

- A suite edit runs that suite only.
- Production `.gd` and `tests/support/*.gd` walk reverse edges to the first suite depth, stopping at allowlisted hubs.
- A hub ([`arch_test_hubs.toml`](../tools/arch/arch_test_hubs.toml)) pins ≤15 suites; hub internals inherit them. A 0-suite orphan without a hub, or >15 suites, fails closed.
- `--check-complete` fails any new 16th consumer.
- Hub pins are shrink-only; arch-lint enforces ≤400/25 and non-growing public methods. Target: fewer than five hubs.
- ≤15 suites/file, ≤38 suites/PR and 8 min wall are gates; [`test_impact_map.gd`](../tests/test_impact_map.gd) pins invariants.

## E2E smoke (tier 1)

Two legs, one `e2e-smoke` job (**≤4 min**), each with its own budget.

- [`tools/e2e/e2e_smoke.gd`](../tools/e2e/e2e_smoke.gd) — one **sim-only** Manchester United v Manchester City
  match (seed **1000**) to full time — no pitch, HUD or highlights. Any scoreline passes,
  **0-0 included**; **≤130 s**.
- [`tools/e2e/all_leagues.gd`](../tools/e2e/all_leagues.gd) — every seed competition (seed
  **1200**), Auto fixtures, **≥21** calendar days; due in-window matches must be played
  (out-of-window calendars skipped). Wall **≤120 s**.

Each leg checks its budget while it works **and** on exit.

## ToI August e2e (tier 2)

[`tools/e2e/toi_august.gd`](../tools/e2e/toi_august.gd) — MUN + RMA, seed **60**, **`PL`+`LL`**, through August; **≤15 min**.

## Poisson-agreement census (tier 2)

`playtests/census` plays fixed-seed full matches (MCI v IPS, MCI v MCI) and hard-gates two bands: goal dispersion vs Poisson λ, and **mean goals vs mean displayed xG**. Each is a **10% target** with a two-sided **95% allowance** at n=32 (`CensusLib`; ≈±67%/±30%), **≤150 s** per match (runner-class headroom). `.github/workflows/census.yml` shards; `test_census_aggregate.gd` pools and asserts both. Numbers: wiki poisson-model.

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
```

## Coverage scope

Measured: `scripts/`, `scenes/`, `ui/`, `autoload/`.

| Excluded | Why |
|----------|-----|
| `tools/` | Dev probes, not player code (`gd-tools.toml`) |
| `scripts/view/pitch_view.gd`, league sheet paint | Rendered-frame paint; suite is headless (`# gd-tools: no cover`) |

Instrumentation notes (`coverage show --min 90` lists gaps): `match` arms with a
body need block form (inline arms drop the file); a ternary in `:=` needs a type.

## Speed rules

- Prefer pure fixtures over full UI mounts; cache in `before_all`; one `PoissonModel` per fixture.
- Negative shapes prune a restored snapshot; never mint a season inside a test.
- Point save/cache at `TestScratch`; heavy suites `release()` in `after_all`.
- Mint through `TestPristineSeasons` (per-process cache). Rollover shapes: tier-2 only.
- Keep PR suites under 8 min (`--durations`). Size gate: `lint_pr_size.py --estimate` (≤64 files / ≤2880 churn / ≤38 suites) — [pull-requests.md](pull-requests.md).
