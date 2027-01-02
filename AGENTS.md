# Agent guide — Footballsim

Godot 4 football sim for **desktop** (Windows, macOS, Linux) and **mobile** (Android, iOS). Prefer reuse. Player is god-like (not club manager); sim engines drive outcomes.

## Always refer to

| Doc | Use |
|-----|-----|
| [Simulation rules (wiki)](https://github.com/waigore/footballsim/wiki) | Rules source of truth (P2) |
| [UX visual rubrics (wiki)](https://github.com/waigore/footballsim/wiki/ux-visual-rubrics) | UX VLM CI visual pass/fail |
| [`docs/requirements.md`](docs/requirements.md) | Product pillars P1–P5 (`REQ-*`) |
| [`docs/rubric.md`](docs/rubric.md) | Evaluation gate (`RUB-*`) |
| [`docs/pull-requests.md`](docs/pull-requests.md) | PR base rules (`gh`, required checks) |
| [`docs/android-debug.md`](docs/android-debug.md) · [`ios-debug.md`](docs/ios-debug.md) | Debug APK/IPA (`android-debug` / `ios-debug`) |
| [`docs/skills.md`](docs/skills.md) | Project skills + agent facades |
| [`docs/README.md`](docs/README.md) | Docs index |

## Docs policy

Root and `docs/` Markdown **≤ 500 words** (fenced code excluded). CI `docs-lint` (`python tools/lint/lint_docs_words.py`). Prefer tables/bullets; long mechanics → wiki.

**No `.gd` comments** in `scripts/`/`tests/`/`playtests/` (`#`/`##`/`//`/`/* */`); wiki is SoT. CI `no-comments-lint`. Only `# gd-tools: no cover start|end` allowed. `tools/`+YAML free.

## Stack

- Engine: Godot 4.8.x · typed GDScript
- Scenes: `.tscn` + scripts; logic in scripts / sim modules, composition in scenes
- Tests: [`gd-tools`](https://github.com/mansyar/gd-tools) (`GdToolsTest`); PR **tier 1** impacted + **80%** patch (**≤8 min**); **tier 2** every 4h on change + 90%; e2e smoke **≤4 min** — [`docs/testing.md`](docs/testing.md).

## Layout

| Path | Use |
|------|-----|
| `scenes/` | Screens and gameplay scenes |
| `scripts/` | Shared / sim / non-scene scripts |
| `ui/` | UI scenes, themes, components |
| `assets/` | Art, audio, fonts |
| `autoload/` | Allowlisted cross-cutting only (`arch-lint`) |
| `tests/` · `playtests/` | Suite / drives |
| `tools/` | Dev tooling by family (lint, constraints, formal, shots, seed, sim, profile, e2e, ux_vlm, ci) |
| `addons/gd-tools-*` | Vendored gd-tools addons |

## Conventions

- **Reuse first**; typed GDScript; signals over deep reach-ins. Scripts ≤400 lines / ≤25 methods; size allowlist ≤5, shrink-only (`arch-lint`).
- **Sim vs UI**: engines deterministic/seedable, testable without UI; sim/data never load ui/view; god-actions are explicit sim inputs.
- **Input**: mouse/keyboard + touch via InputMap.
- **UI**: containers + anchors + theme; no fixed pixel layouts; no hover-only critical UX.
- **Exports**: platform diffs isolated; shared core. P3 + static P1 (2D/icons/hover) gated by `arch-lint`.
- **Perf**: [profiling](docs/profiling.md).

## Do / don’t

- Keep scenes focused; guard early; shallow nesting.
- Do open/merge PRs with `gh`; wait for required checks — [`docs/pull-requests.md`](docs/pull-requests.md).
- Don’t commit `.godot/`, non-addon `*.uid`, export caches, or local overrides.
- Don’t add plugins without need; don’t hard-code resolutions or OS names.
- Don’t bypass or force-merge required PR checks.
- Don’t leave `tools/issueN_*` / `probe*` / `test_*` (`tools-hygiene`).
- Don’t build “manage this club” mode or licensed real-world data unless asked.

## Project skills

Do **not** create, edit, rename, or delete project skills unless **explicitly** asked. Scope: `.agents/skills/` (incl. README), facades (`.cursor/skills/`, `.opencode/skill/`, `.grok/skills/`), `docs/skills.md`. Side edits banned; CI `skills-isolation` fails code∩skills PRs.

## When unsure

Match neighboring naming, folders, patterns. Prefer simulation fidelity and a small testable surface over extra layers.
