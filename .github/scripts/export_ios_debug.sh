#!/usr/bin/env bash
# Export the project as a debug-signed iOS IPA (Godot preset "iOS Debug").
#
# CI only. Refuses to run elsewhere because it rewrites export_presets.cfg
# team / version fields for this Godot 4.8 export.
#
# Required environment:
#   IOS_EXPORT_CI=1
#   IOS_DEBUG_TEAM_ID              10-char App Store Team ID
#   GODOT_IOS_PROVISIONING_PROFILE_UUID_DEBUG
# Optional:
#   IOS_VERSION                   CFBundle short/version (default 1.0)
#   IOS_CODE_SIGN_IDENTITY_DEBUG  default "Apple Development"
#
# Usage: export_ios_debug.sh <output.ipa>
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT="$ROOT"
PRESET="$PROJECT/export_presets.cfg"
OUTPUT="${1:-}"

fail() {
  echo "error: $*" >&2
  [[ -n "${GITHUB_ACTIONS:-}" ]] && echo "::error::$*"
  exit 1
}

[[ "${IOS_EXPORT_CI:-}" == "1" ]] || fail "IOS_EXPORT_CI=1 is required; this script rewrites export_presets.cfg"
[[ -n "$OUTPUT" ]] || fail "usage: export_ios_debug.sh <output.ipa>"
[[ -f "$PROJECT/project.godot" ]] || fail "missing project.godot"
[[ -f "$PRESET" ]] || fail "missing $PRESET"
command -v godot >/dev/null 2>&1 || fail "godot is not on PATH"
[[ "$(uname -s)" == "Darwin" ]] || fail "iOS export requires macOS with Xcode"
command -v xcodebuild >/dev/null 2>&1 || fail "xcodebuild is required (install Xcode)"

team="${IOS_DEBUG_TEAM_ID:-}"
[[ -n "$team" && ${#team} -eq 10 ]] || fail "IOS_DEBUG_TEAM_ID must be the 10-character App Store Team ID"
uuid="${GODOT_IOS_PROVISIONING_PROFILE_UUID_DEBUG:-}"
[[ -n "$uuid" ]] || fail "GODOT_IOS_PROVISIONING_PROFILE_UUID_DEBUG is required"
identity="${IOS_CODE_SIGN_IDENTITY_DEBUG:-Apple Development}"
version="${IOS_VERSION:-1.0}"

backup="$(mktemp)"
cp "$PRESET" "$backup"
cleanup() {
  local status=$?
  cp "$backup" "$PRESET"
  rm -f "$backup"
  exit "$status"
}
trap cleanup EXIT

# Patch the iOS Debug preset only (preset.1).
awk -v team="$team" -v identity="$identity" -v version="$version" '
  BEGIN { in_ios=0 }
  /^\[preset\.[0-9]+\]$/ { in_ios=0 }
  /^name="iOS Debug"$/ { in_ios=1 }
  in_ios && /^application\/app_store_team_id=/ {
    print "application/app_store_team_id=\"" team "\""
    next
  }
  in_ios && /^application\/code_sign_identity_debug=/ {
    print "application/code_sign_identity_debug=\"" identity "\""
    next
  }
  in_ios && /^application\/short_version=/ {
    print "application/short_version=\"" version "\""
    next
  }
  in_ios && /^application\/version=/ {
    print "application/version=\"" version "\""
    next
  }
  { print }
' "$backup" >"$PRESET"

grep -q "^name=\"iOS Debug\"$" "$PRESET" || fail "export preset is missing iOS Debug"
grep -q "^application/app_store_team_id=\"${team}\"\$" "$PRESET" || fail "failed to set application/app_store_team_id"
grep -q "^application/bundle_identifier=\"com.waigore.footballsim.debug\"\$" "$PRESET" || fail "iOS Debug bundle id mismatch"

mkdir -p "$(dirname "$OUTPUT")"
# Export into a directory; Godot writes the .ipa beside the Xcode project.
export_dir="$(mktemp -d "${TMPDIR:-/tmp}/footballsim-ios-export.XXXXXX")"
godot --headless --path "$PROJECT" --import --quit
godot --headless --path "$PROJECT" --export-debug "iOS Debug" "$export_dir/footballsim.ipa"
if [[ -f "$export_dir/footballsim.ipa" ]]; then
  cp "$export_dir/footballsim.ipa" "$OUTPUT"
elif [[ -f "$export_dir/footballsim.xcarchive" ]]; then
  fail "export produced an archive but no IPA; check signing secrets and provisioning"
else
  # Some Godot builds place the IPA under the export dir with another name.
  found="$(find "$export_dir" -maxdepth 2 -name '*.ipa' -type f | head -n 1 || true)"
  [[ -n "$found" ]] || fail "export did not produce an IPA under $export_dir"
  cp "$found" "$OUTPUT"
fi
[[ -f "$OUTPUT" ]] || fail "export did not produce $OUTPUT"
rm -rf "$export_dir"
echo "exported $OUTPUT"
