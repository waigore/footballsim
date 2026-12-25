# UX VLM gate

Shared checker for PR and tier-2 visual QA. Rubrics SoT:
[UX — Visual rubrics](https://github.com/waigore/footballsim/wiki/ux-visual-rubrics).

## Files

| Path | Role |
|------|------|
| `rubrics.yaml` | Pass/fail criteria (mirrors wiki) |
| `screens.yaml` | Screen id → kind, CTA, scripts, `baseline_url`; `support_paths` |
| `catalogue.py` | Load/validate; completeness; path map; Evidence SHA-256 |
| `check_screens.py` | Grade images (URL or live PNG); CTA enforce |
| `pr_gate.py` | PR: completeness → Evidence hash → VLM |
| `../shots/run.gd --theme=ux_catalogue_shots` | Godot/xvfb poses → `shots/ux_vlm/<id>.png` |

## Fail-closed completeness

Every `scripts/ui/**/*.gd` must appear under a screen’s `scripts:` or
`support_paths` (shrink-only helpers). Tier-1 `test_catalogue.py` / `pr_gate`
and tier-2 `ux-vlm-catalogue` both fail if any path is missing. An unmapped
changed UI path fails the PR gate even when siblings map.

## Evidence freshness (PR)

1. Wiki raw URL under `evidence/images/` containing the `screen_id`.
2. Must not equal any catalogue `baseline_url`.
3. **SHA-256** of the URL body must equal `shots/ux_vlm/<screen_id>.png` from
   this job (CI verifies). Upload the live capture PNG (e.g. from the
   `ux-vlm-shots` artifact) before the gate can pass.

## Live capture

```bash
xvfb-run -a --server-args="-screen 0 1920x1080x24" \
  godot --path . --resolution 1600x900 \
    --script res://tools/shots/run.gd -- --theme=ux_catalogue_shots --screens=new-league
```

Tier-2 grades `--mode live`. PR grades affected live PNGs after hash verify.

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
python tools/ux_vlm/pr_gate.py --base origin/main --pr-body @body.md
python tools/ux_vlm/check_screens.py --mode live --shots-dir shots/ux_vlm
```

PR image cap = catalogue size (≤30). Tier-2 live catalogue ≤15 min.

## `logo-vlm` gate

Verifies code-drawn club and competition logos (`scripts/ui/logos/**`) are
**≥ 80% similar** to their real-world reference logos (fetched at runtime from
`logo_references.yaml`; zero logo assets committed to git). Synthetic stub
clubs (`^[A-Z]{3}-[A-Z]{3}R[0-9]{2}$`) are exempted.

```bash
python tools/ux_vlm/test_logo_vlm.py
godot --path . --resolution 512x512 \
  --script res://tools/shots/run.gd -- --theme=logo_vlm_shots --ids=club:ENG-ARS1,club:ENG-MUN1
python tools/ux_vlm/check_logos.py --ids club:ENG-ARS1,club:ENG-MUN1 --shots-dir shots/logo_vlm
python tools/ux_vlm/logo_gate.py --base origin/main --shots-dir shots/logo_vlm
```
