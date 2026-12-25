---
name: author-vector-logos
description: |-
  Author faithful code-drawn GDScript club crests and competition emblems for
  VectorLogo / LogoRegistry using a reference-first decomposition, strict
  normalized symmetry, layered bottom-to-top construction (with arc_text for
  curved banners), and a mandatory Godot render-and-inspect loop so every real
  logo passes the logo-vlm >= 80% similarity gate. Use when authoring or
  improving club/competition logos (#2572, #2573, #2574) or fixing logo-vlm
  similarity failures.

  Examples:
    - "author Premier League club crests" -> reference -> build -> render -> inspect -> logo-vlm
    - "fix Man Utd logo failing logo-vlm" -> compare vs reference -> rebuild -> verify >=80%
    - "add UEFA competition emblems" -> same layered + render-and-inspect loop
---

# Author Code-Drawn Vector Logos (`VectorLogo`)

Build faithful, real-world club crests and competition emblems in pure GDScript
(`LogoGeometry` + `LogoRenderer` primitives) that pass the CI **`logo-vlm`**
side-by-side similarity gate (**>= 80%** against the real reference logo).

## Hard rules (fail-closed in CI)

- **Zero raw logo assets**: Never commit `.svg`, `.png`, `.webp`, `.jpg`, or
  raw `<svg` XML strings (`python3 tools/lint/lint_no_logo_assets.py`).
- **Zero `.gd` comments**: No `#`/`##`/`//` comments in `scripts/` or `tests/`
  (`no-comments-lint`).
- **Modular sizing**: Keep every recipe script under
  `scripts/ui/logos/{clubs,competitions}/` at **<= 400 lines** and
  **<= 25 methods** (`arch-lint`, no new size-allowlist entries), with zero
  `_draw()` calls (`lint_ui.py`).
- **Batch size**: Keep PRs to **<= 100 real logos** (ideally one league or
  nation per PR, 12–36 clubs) so `logo-vlm` stays well under CI timeout.
- **Synthetic stub exemption**: Clubs matching `^[A-Z]{3}-[A-Z]{3}R[0-9]{2}$`
  (`stub = 1`, 482 clubs) have no real-world emblem and are automatically
  exempted from `logo-vlm` (still give them clean, distinct bespoke recipes).

## Step 1 — Fetch and inspect the real reference FIRST

Never author a real-world crest from memory.

1. Find an authoritative HTTPS raster PNG URL for each real club or competition
   (e.g. ESPN CDN `https://a.espncdn.com/i/teamlogos/soccer/500/<id>.png` or a
   Wikimedia Commons PNG thumbnail) and register it in
   `tools/ux_vlm/logo_references.yaml` under `club:<id>` or `comp:<id>`.
2. Download and **visually open** the reference PNG before writing coordinates.
3. Decompose the reference against the 5 `logo-vlm` rubric criteria
   (`tools/ux_vlm/logo_rubric.yaml`, 100 points total, pass >= 80):
   - **Silhouette (20)**: Exact outer contour (shield style, roundel, ribbon
     silhouette, crown/scroll outline, outer border colours).
   - **Palette (25)**: Exact hex colours and foreground/background polarity.
     Verify banner vs text and top-band vs bottom-band colours — never invert.
   - **Layout (20)**: Internal structural divisions (stripes, hoops, halves,
     quarters, chevrons, concentric rings, top/bottom bands, banners).
   - **Iconic motif (25)**: Signature emblem (cannon, ship, devil, lion, eagle,
     star count, trophy, ball, monogram), orientation, and relative scale.
   - **Text (10)**: Exact spelling, **exact casing** (e.g. `"Arsenal"` vs
     `"ARSENAL"`), founding year, and straight vs curved placement.

## Step 2 — Enforce `[0..1] x [0..1]` symmetry (`x = 0.5` axis)

All `LogoGeometry` coordinates live in normalized `[0.0 .. 1.0]` space centered
on `x = 0.5`.

- Use `LogoGeometry.mirror_x(pts, 0.5)` to mirror paired left/right motifs
  (scrolls, wings, laurels, side footballs, stars).
- Use `LogoGeometry.symmetric_poly(left_half, 0.5)` for symmetrical shields,
  crowns, ribbons, and domes so left and right contours are mathematically
  identical and script line count stays compact.
- **Avoid center seams**: Pass only the outer contour from left to `x = 0.5`
  into `symmetric_poly` — do not drop back along `x = 0.5` inside `left_half`.

## Step 3 — Build in strict bottom-to-top layers

Order the `layers` array strictly back-to-front:

1. **Outer scrolls / crown / backing silhouette** (`poly` with outer `stroke`).
2. **Outer shield / ring + inner border / trim** (`poly` + optional `line`).
3. **Field pattern (clipped)** — stripes, halves, hoops, sash, chevrons using
   `clip: inner_shield` (`LogoGeometry.band_polys` or custom polygons).
4. **Centerpiece emblem / iconic motif** — bold geometric polygons and lines
   with crisp contrast outlines so the symbol reads clearly at both 56px and
   512px.
5. **Typography** (bundled `UiTheme` font only; zero external font/image deps):
   - Straight headers/monograms: `{"t": "text", "text": ..., "cx": ..., "cy": ..., "w": ..., "h": ..., "size": ..., "color": ..., "bold": true}`
   - Curved rings and banners: `{"t": "arc_text", "text": ..., "cx": ..., "cy": ..., "r": ..., "start_deg": ..., "end_deg": ..., "size": ..., "color": ..., "bold": true, "inward": false}`
   - Set `"inward": false` on top arcs (e.g. `start_deg: -142`, `end_deg: -38`)
     and `"inward": true` on bottom arcs (e.g. `start_deg: 124`, `end_deg: 56`)
     so bottom text reads left-to-right right-side-up.
6. **Foreground accents** — stars, side footballs, founding year, outer stroke
   cleanup.

Wire the new module into `scripts/ui/logos/logo_registry.gd`
(`has_bespoke_club`/`club_spec` or `has_bespoke_competition`/`competition_spec`).

## Step 4 — Mandatory render-and-inspect + `logo-vlm` loop

Never push code-drawn logos without visually inspecting the rendered PNGs.

1. Render the changed IDs at 512x512 in Godot:
   ```bash
   godot --path . --resolution 512x512 \
     --script res://tools/shots/run.gd -- \
     --theme=logo_vlm_shots --ids=club:ENG-ARS1,club:ENG-MUN1
   ```
   (On macOS, invoke `/Applications/Godot.app/Contents/MacOS/Godot`; run
   `godot --headless --path . --import --quit` first if new `class_name`
   scripts were added.)
2. **Visually inspect every `shots/logo_vlm/<kind>__<id>.png` side-by-side
   against its reference PNG** and fix before proceeding:
   - Inverted colours or missing contrast outlines
   - Text overflowing banners, clipped letters, or wrong casing
   - Self-overlapping `symmetric_poly` seams or misaligned motifs
   - Oversized/undersized padding or clipped outer borders
3. Run the local checks:
   ```bash
   python3 tools/lint/lint_no_logo_assets.py
   python3 tools/lint/lint_no_comments.py
   python3 tools/lint/lint_arch.py
   python3 tools/lint/lint_ui.py
   python3 tools/ux_vlm/test_logo_vlm.py
   ```
4. If `CHEAPER_INFERENCE_API_KEY` is available locally, run the live VLM check
   before pushing (otherwise verify on the PR's `CI/logo-vlm` job):
   ```bash
   python3 tools/ux_vlm/check_logos.py \
     --ids club:ENG-ARS1,club:ENG-MUN1 \
     --shots-dir shots/logo_vlm
   ```
   Iterate on any logo scoring `< 80%` using its per-criterion breakdown
   (`silhouette`, `palette`, `layout`, `motif`, `text`) until all pass.
