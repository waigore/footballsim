# UX layouts (elucidate design)

When the design changes **player-visible UX** (screens, panels, chrome, control
placement, density, discoverability), the landed issue **must** include layout
diagrams of every affected surface. Pure sim/rules with no UI change → mark N/A.

## When required

| Situation | Action |
|-----------|--------|
| Screens, panels, chrome, controls, or layout change | **Required** — one ASCII diagram per affected surface |
| Touch vs mouse/keyboard placement differs | Show both (or annotate one diagram) |
| Desktop vs mobile layout differs | Show both sizes, or one with narrow/wide notes |
| No player-visible UI change | `## UX layouts` → `N/A — <one-line reason>` |

## Shape on the issue

Place under **`## UX layouts`** (after Proposal / Expected, before Acceptance):

- Surfaces: screen / panel names
- Platforms: desktop + mobile notes, or same on both
- One `### <Surface name>` heading per surface
- Under each heading, an ASCII diagram in a fenced `text` block showing regions,
  primary actions, and secondary chrome (not pixel art)

Example skeleton:

    ## UX layouts
    - Surfaces: Match HUD; pause menu
    - Platforms: same hierarchy on desktop + mobile; touch targets ≥44 CSS-px equivalent

    ### Match HUD (desktop)
    ```text
    +------------------------------------------+
    | brand / score                            |
    |------------------------------------------|
    | pitch view                               |
    |------------------------------------------|
    | speed · highlights · pause               |
    +------------------------------------------+
    ```

## Rules

- ASCII in fenced `text` blocks only (GitHub-readable; no binary mockups required).
- Show hierarchy: regions, primary actions, secondary chrome — not pixel art.
- Match the precise design in Proposal / Expected; if they diverge, fix the prose.
- One diagram per distinct surface; batch trivial shared chrome into one note.
- Interactive elucidate: include diagrams in the draft before the intent ask so
  the owner can revise layout with the reading.
