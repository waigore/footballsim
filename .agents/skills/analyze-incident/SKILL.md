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

# Analyze incident

Triage one debug incident (`DBG-XXXXX`). Deliverable: a critical classification
(**bug**, **enhancement**, or **mixture**) backed by evidence, followed by
issue capture/filing (offered in interactive mode; executed in headless mode).
Do **not** fix code, open a PR, or edit the wiki here.

## Sources

| Source | Role |
|--------|------|
| [`docs/debug-mode.md`](../../../docs/debug-mode.md) | Bridge endpoints + incident file layout |
| [Wiki Simulation rules](https://github.com/waigore/footballsim/wiki) | Rules SoT — alignment check |
| [`docs/requirements.md`](../../../docs/requirements.md) | Pillars / `REQ-*` |
| [`file-github-issue`](../file-github-issue/SKILL.md) | Bug / small enhancement filing |
| [`capture-requirements`](../capture-requirements/SKILL.md) | Multi-system / ambiguous enhancement capture |
| [`../_shared/plain-english.md`](../_shared/plain-english.md) | Human-facing wording |
| [`../_shared/formal-verification.md`](../_shared/formal-verification.md) | Formal verification check when sim rules apply |

## Workflow

1. **Fetch artifacts** for `DBG-XXXXX`:
   - Prefer the live debug bridge (`127.0.0.1:8765`, or `--debug-port`):
     `GET /incidents/<key>`, `/incidents/<key>/screenshot?frame=crop` and `full`,
     and `/incidents/<key>/match-trace`.
   - If the bridge is unreachable, read `user://debug/incidents/<key>/` on disk
     (`incident.json`, `crop.png`, `full.png`, `match_trace.json`) under Godot's
     `app_userdata/Football Sim/debug/incidents/<key>/`.
   - Visually inspect `crop.png` and `full.png`; read `incident.json`
     (comment, tag, screen, breadcrumbs, affected Controls/entities) and
     `match_trace.json` if present. If the key is missing, report and stop.

2. **Evaluate critically** (do **not** blindly trust the capture's `Bug` /
   `Enhancement` tag):
   - Ground the report in the codebase (`scripts/`, `scenes/`, `ui/`) and
     compare actual behavior against wiki Simulation rules and `REQ-*`.
   - Classify as:
     - **Bug** — broken or wrong behavior vs wiki rules, `REQ-*`, or code intent.
     - **Enhancement** — works as built/specified, but asks for new capability,
       UX polish, or a rule change.
     - **Mixture** — contains both a defect and a separate enhancement; split
       explicitly into the bug part(s) and enhancement part(s).
   - Summarize: **verdict**, **evidence** (what screenshot/trace/breadcrumbs
     show), **likely locus**, and **wiki alignment** (`matches` / `conflicts` /
     `rules silent`).

3. **Act by mode**:
   - **Interactive mode** (user in live chat): Present the analysis and **offer**
     to proceed with the matching next step — `file-github-issue` for a bug or
     small enhancement, `capture-requirements` for a large/multi-system/ambiguous
     enhancement, or both for a mixture. Wait for the user's choice before
     creating any issues.
   - **Headless mode** (autonomous / non-interactive dispatch): Do not wait for
     confirmation; check open issues for duplicates first (if a clear duplicate
     exists, stop and report its URL), then proceed directly:
     - **Bug** → file `help wanted` + `bug` per `file-github-issue`.
     - **Enhancement** → write a concise requirement pack across affected
       `capture-requirements` dimensions (no interview) and file `help wanted` +
       `enhancement` (container + sub-issues if ≥2 workstreams; `question` if
       design is genuinely open).
     - **Mixture** → file the bug (`help wanted` + `bug`) and enhancement
       (`help wanted` + `enhancement` or `question`) separately and cross-link them.
     - Include `## Formal verification` per `_shared/formal-verification.md`
       when rules/constraints/sim invariants apply (`N/A` for pure UI/UX).

## Rules

- Always cite `DBG-XXXXX` in the summary and any filed issue(s).
- Never accept the capture tag at face value; justify the verdict from evidence.
- Plain English above any `## For agents` block (`_shared/plain-english.md`).
- No code edits, no PRs, no wiki edits in this skill.
