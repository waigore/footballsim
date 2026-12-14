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

# Export iOS debug

Thin skill. The contract is [`docs/ios-debug.md`](../../../docs/ios-debug.md). Do not invent a parallel local export path.

## Steps

1. **Read** the contract.
2. **Follow** its agent procedure (PR into `ios-debug`, conflict sync favoring `main`, wait for the Action, report the release and `.ipa` URLs).
3. **Stop** when the prerelease asset is downloadable, or when a blocker needs the user (auth, missing `ios-debug` branch, missing Apple signing secrets, failed export).

## Rules

- Explicit only for local builds: do not run `.github/scripts/export_ios_debug.sh` or install Xcode/templates for this skill unless the user asked for a local export.
- Do not force-push `ios-debug` or invent unsigned/TestFlight deliverables.
- Do not treat an open PR or a green check alone as done; the deliverable is the GitHub Release IPA URL.
- If the Action fails because signing secrets are missing, report that blocker; do not fall back to a local export.
