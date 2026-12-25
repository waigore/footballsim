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

# Author Code-Drawn Vector Logos (facade)

Canonical instructions: [`.agents/skills/author-vector-logos/SKILL.md`](../../../.agents/skills/author-vector-logos/SKILL.md).

Read that file and its `references/` as needed, then run the workflow there. Do not invent a parallel process.
