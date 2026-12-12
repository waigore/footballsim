---
name: export-ios-debug
description: |-
  Publish a debug-signed iOS IPA via the iOS debug GitHub Action and a
  GitHub Release under ios-debug/. Never export locally unless the
  user explicitly asks for a local build. Use when the user wants an iOS
  debug IPA, debug build, or a downloadable IPA on GitHub.

  Examples:
  - user: "Create me an ios debug build" → PR into ios-debug, wait, give IPA URL
  - user: "I need a debug IPA on GitHub" → same path; report the release download link
  - user: "Export the iOS IPA locally" → only then consider a local export; otherwise Actions
---

# Export iOS debug (facade)

Canonical instructions: [`.agents/skills/export-ios-debug/SKILL.md`](../../../.agents/skills/export-ios-debug/SKILL.md).

Read that file and its `references/` as needed, then run the workflow there. Do not invent a parallel process.
