---
name: analyze-incident
description: |-
  Inspect a Footballsim debug incident (DBG-XXXXX) from the debug bridge or
  userdata store, visually review its screenshots and trace/breadcrumbs against
  code and wiki rules, and critically classify it as a bug, enhancement, or
  mixture of both. In interactive mode, offer to capture requirements and/or
  file GitHub issue(s); in headless mode, proceed to capture and file directly.
  Use when given a DBG- incident ID or asked to triage/analyze a debug capture.

  Examples:
    - "analyze DBG-7K3Q9" → inspect artifacts → classify → offer to file
    - headless dispatch with DBG-7K3Q9 → inspect → classify → file issue(s)
---

# Analyze incident (facade)

Canonical instructions: [`.agents/skills/analyze-incident/SKILL.md`](../../../.agents/skills/analyze-incident/SKILL.md).

Read that file and its `references/` as needed, then run the workflow there. Do not invent a parallel process.
