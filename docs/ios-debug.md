# iOS debug IPA

Debug IPAs are produced only by GitHub Actions, never by a local Godot export unless the user explicitly asks for a local build.

## Trigger

Workflow: [`.github/workflows/ios-debug.yml`](../.github/workflows/ios-debug.yml).

It runs on `pull_request` (`opened` / `synchronize` / `reopened`) into the long-lived **`ios-debug`** branch (same-repo heads only). A push to that branch alone does not build.

The job exports preset `iOS Debug` via [`.github/scripts/export_ios_debug.sh`](../.github/scripts/export_ios_debug.sh) (CI-only: requires `IOS_EXPORT_CI=1`) on `macos-latest`. Bundle `com.waigore.footballsim.debug`, arm64, signed with GitHub Secrets (not committed keys). See [`export_presets.cfg`](../export_presets.cfg).

## Secrets (required for a green build)

| Secret | Contents |
|--------|----------|
| `IOS_DEBUG_TEAM_ID` | 10-char App Store Team ID |
| `IOS_DEBUG_CERTIFICATE_P12` | base64 `.p12` (Apple Development) |
| `IOS_DEBUG_CERTIFICATE_PASSWORD` | `.p12` password |
| `IOS_DEBUG_PROVISIONING_PROFILE` | base64 `.mobileprovision` (device UDID(s) registered) |

Until these are set, the workflow **fails loudly** (scaffold ready; no installable IPA).

## Publish

On success: prerelease tagged `ios-debug/<YYYY-MM-DD>/<sha>` (UTC), titled `ios-debug <YYYY-MM-DD> <12-char-sha>`, asset `footballsim-<12-char-sha>-debug.ipa`.

Install a signed IPA with Xcode / Apple Configurator on a device listed in the provisioning profile. Unsigned IPAs do not install on a phone.

## Agent procedure

1. Prefer current `main` as the IPA contents. Open a same-repo PR **into** `ios-debug`.
2. If `main` → `ios-debug` conflicts, branch from `origin/ios-debug` (`chore/ios-debug-sync`), merge `origin/main`, resolve **in favor of `main`**, push, retarget. Never force-push `ios-debug`.
3. Wait for the **iOS debug** check. Report the release URL and `.ipa` download URL. If the check fails on missing secrets, report that blocker; do not invent a local export.
4. Leave auto-merge alone unless asked; merging updates `ios-debug` for the next sync.
5. Give that PR its **own head branch** (auto-merge `--delete-branch` closes shared heads).

## Out of scope

- Local Xcode / Godot template install for this path
- Unsigned IPA or TestFlight as the default deliverable
- App Store / release signing
- Editing the workflow or secrets unless the user asked
