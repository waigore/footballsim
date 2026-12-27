---
name: create-custom-club
description: |-
  Create, edit, or clone a Footballsim custom club through a guided conversation
  backed by tools/custom_club/club_tool.sh. Explains real game-computed impacts,
  offers 2–3 tailored suggestions when the user is unsure, and verifies the saved
  club through real game load paths before offering to launch the game. Use when
  the user asks to create or build a custom club, edit or clone a saved custom
  club, change a saved club's colours, squad or stature, or wants ideas for a
  new club.

  Examples:
    - "create a custom club" → Guided Wizard with impact explanations and suggestions
    - "build a club with the wizard" → Guided Wizard
    - "make me a quick club called Harbour Rovers" → Quick Create
    - "edit my custom club Redwood Athletic" → Edit/Clone Existing
    - "change my saved club's colours, squad or stature" → Edit/Clone Existing
    - "clone Redwood Athletic as Harbour Rovers" → Edit/Clone Existing
---

# Create custom club (facade)

Canonical instructions: [`.agents/skills/create-custom-club/SKILL.md`](../../../.agents/skills/create-custom-club/SKILL.md).

Read that file and its `references/` as needed, then run the workflow there. Do not invent a parallel process.
