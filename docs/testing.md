# Testing

## Tiers

| Tier | When | Scope / gate | Budget |
|------|------|--------------|--------|
| **0 (preflight)** | PR push | `changes`, diff-local `static-lints`, `compile-check` | **≤1 min** |
| **1 (PR)** | Code/UI PRs | Batched impacted suites (heavy DB deferred), **diff-scoped 80% patch**, path-scoped `e2e-leg` matrix (`e2e-smoke` gate), deterministic `ux-vlm` (geometry + scoped `ui_playtest`) | tests **≤4 min**; e2e **≤10 min**; ux-vlm **≤10 min** |
| **2 (trunk)** | Every **4h** if `main` moved | Batched full suite + **90%**, live `ux-vlm-catalogue`, `ui-playtest-e2e`, query gates, change-gated Alloy/census/E2Es | shard **≤20 min**; UX **≤15 min** |
| **3 (nightly)** | Daily **18:00 UTC** (+ manual) | Unconditional Alloy (22), census, `movement-final`, full E2E matrix, live VLM, telemetry, `auto-ratchet` PR | Async |

Push-main, Tier-2, and Tier-3 failures report to sticky `ci-tier2` + `todo` via [`report_trunk_failure.py`](../tools/ci/report_trunk_failure.py).

## Impact selection & batching

[`select_impacted_tests.py`](../tools/ci/select_impacted_tests.py) walks the `class_name` + path graph ([`dep_graph.py`](../tools/ci/dep_graph.py)).

- Suite edits run alone.
- Foundation hubs ([`arch_test_hubs.toml`](../tools/arch/arch_test_hubs.toml)) pin ≤15 suites; 0-suite orphans fail closed.
- DB suites ≥30 s defer to Tier 2/3 unless directly edited; deferred files list in `.gd-tools/deferred-files.txt`.
- [`run_batched_tests.py`](../tools/ci/run_batched_tests.py) builds a diff-only plan (`origin/main...HEAD`); batches pure (`parallel=4`, batch=16); Tier 2 batches stateful/DB (`parallel=2`, batch=16) to amortise boot. Tier 1 isolates them; full coverage is Tier 2 only.

## Test purity rules

[`lint_test_purity.py`](../tools/lint/lint_test_purity.py) enforces:

- Pure `scripts/sim/` or `scripts/ai/` modules need a zero-DB unit suite (legacy gaps in shrink-only [`test_purity_allowlist.json`](../tools/arch/test_purity_allowlist.json)).
- New/edited DB tests may not boot a season to assert only pure modules.
- `tests/unit/` and `"unit"`-tagged suites stay DB/UI-free; no per-test `LeagueSeason.create()`.
- New `tests/test_*.gd` files cannot instantiate `LeagueScreen` or load `res://scenes/`.

## E2E manifest & layout audits

All `SceneTree` runners under `tools/e2e/` register in [`e2e_manifest.toml`](../tools/e2e/e2e_manifest.toml) ([`lint_e2e_manifest.py`](../tools/lint/lint_e2e_manifest.py)). [`select_e2e.py`](../tools/ci/select_e2e.py) drives parallel Tier-1 `e2e-leg` runners (narrow `pr_paths` on `pr_and_tier2`), Tier-2 matrix, and nightly Tier-3. Details: [E2E Test Suite](https://github.com/waigore/footballsim/wiki/e2e-test-suite).

Every leg attaches [`e2e_runtime_gate.gd`](../tools/e2e/e2e_runtime_gate.gd) (fails on unexpected engine errors; intentional ones use `allow_next` / `expect_error`) and [`e2e_scratch.gd`](../tools/e2e/e2e_scratch.gd) (per-PID saves/custom content, cleaned on exit). Pass `-- --fail-file=<path>` for the JSON failure payload.

PR `ux-vlm` runs deterministic geometry audits (`--audit-only --audit-diff-local --audit-viewports=desktop,phone_portrait`, one boot) and headless [`ui_playtest.gd`](../tools/e2e/ui_playtest.gd) (`--screens=`, `--diff-local`; off-main routes). VLM grading runs in Tier 2/3.

## UI clipping stress

[`lint_layout_scaling.py`](../tools/lint/lint_layout_scaling.py) in `static-lints` blocks raw font/pixel scaling bypassing shared helpers and rejects fixed-height UI containers combining scaled text or raw heights without a rhythm/scaling helper; legacy files use shrink-only [`layout_scaling_allowlist.json`](../data/layout_scaling_allowlist.json) (diff-local on PRs, fail-closed on trunk, self-tested). Tier-1 [`test_ui_component_clipping.gd`](../tests/test_ui_component_clipping.gd) mounts card, row, pill, dialog and HUD widgets headlessly and audits clipping, border crowding, box overflow and font metrics across `1.0×`–`2.0×` scales, desktop/touch modes and `411`/`913`/`1280`/`1600` widths; known defects use linked shrink-only exceptions checked for staleness.

- Populated audit sub-poses (`league-hub-headlines`, `league-hub-banner`, `league-hub-drawer`, `league-hub-modal`, `match-report-stories`, `match-hud-active`, `encyclopedia-*`) replay under their parent screen; each has a node-presence manifest and unmet requirements fail closed as `pose_unpopulated` (never suppressed).
- Geometry and playtest failures print structured bounds, a one-line local replay command, and JSON. Failures save annotated crops under `.gd-tools/layout-audit-crops/` (max 30 per run), uploaded in `ux-vlm-layout-failures` / `ux-vlm-failures`.

## Local

```bash
godot --headless --path . --script res://tools/ci/check_gd_compile.gd -- scripts/sim/attrs/attributes.gd
python tools/ci/select_impacted_tests.py --check-complete
python tools/lint/lint_test_purity.py --base origin/main
python tools/lint/lint_layout_scaling.py --self-test
python tools/lint/lint_layout_scaling.py --base origin/main
gd-tools test tests/test_ui_component_clipping.gd
python tools/lint/lint_e2e_manifest.py
python tools/ci/run_batched_tests.py --base origin/main --coverage-mode diff --patch-fail-under 80 \
  --suites $(python tools/ci/select_impacted_tests.py --base origin/main)
godot --headless --path . --script res://tools/e2e/ui_playtest.gd -- --viewport=desktop --screens=league-hub --diff-local
godot --headless --path . --script res://tools/e2e/custom_cups_e2e.gd -- --fail-file=.gd-tools/e2e-custom-cups-failures.json
```
