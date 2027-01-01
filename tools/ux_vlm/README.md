# UX VLM gate

Shared checker for PR and tier-2 visual QA. Rubrics SoT:
[UX — Visual rubrics](https://github.com/waigore/footballsim/wiki/ux-visual-rubrics).

## Files

| Path | Role |
|------|------|
| `rubrics.yaml` | Pass/fail criteria (mirrors wiki) |
| `screens.yaml` | Screen id → kind, CTA, scripts, `baseline_url`; `support_paths` |
| `catalogue.py` | Load/validate; completeness; path map |
| `check_screens.py` | Grade images (URL or live PNG); CTA enforce |
| `pr_gate.py` | PR: completeness → live PNG fail-closed → VLM |
| `../shots/run.gd --theme=ux_catalogue_shots` | Godot/xvfb poses → `shots/ux_vlm/<id>.png` |

## Fail-closed completeness

Every `scripts/ui/**/*.gd` must appear under a screen’s `scripts:` or
`support_paths` (shrink-only helpers). Tier-1 `test_catalogue.py` / `pr_gate`
and tier-2 `ux-vlm-catalogue` both fail if any path is missing. An unmapped
changed UI path fails the PR gate even when siblings map.

## Live self-grading (PR)

The PR `ux-vlm` gate captures affected screens from the PR commit and grades
those live PNGs directly. No `## UX screenshots` table or wiki upload is
required. The cap is the catalogue size (`MAX_PR_IMAGES`, 37 today). The gate
fails closed on unmapped `scripts/ui/**`, over-cap screens, missing or empty
PNGs, geometry-audit failure, or a VLM rubric failure. Failure artifacts upload as `ux-vlm-layout-failures`.

## Live capture

```bash
xvfb-run -a --server-args="-screen 0 1920x1080x24" \
  godot --path . --resolution 1600x900 \
    --script res://tools/shots/run.gd -- --theme=ux_catalogue_shots --screens=new-league
```

Tier-2 grades `--mode live`. PR grades affected live PNGs from the same capture.

## Primary CTA

| Kind | Rule |
|------|------|
| `flow` | Must declare `primary_cta.labels` (+ optional `side`) |
| `browse` | BACK ok; no hard label |
| `overlay` | No CONTINUE mandate |

## Env

| Variable | Default |
|----------|---------|
| `CHEAPER_INFERENCE_API_KEY` | required |
| `CHEAPER_INFERENCE_BASE_URL` | `https://api.cheaperinference.com/v1` |
| `CHEAPER_INFERENCE_MODEL` | `qwen3.5-flash` |

```bash
pip install -r tools/ux_vlm/requirements.txt
python tools/ux_vlm/test_catalogue.py
python tools/ux_vlm/pr_gate.py --base origin/main --shots-dir shots/ux_vlm
python tools/ux_vlm/check_screens.py --mode live --shots-dir shots/ux_vlm
```

PR image cap = catalogue size (37 today). Tier-2 live catalogue ≤15 min.
