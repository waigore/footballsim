#!/usr/bin/env bash
# Headless custom club CLI launcher.
# Usage: tools/custom_club/club_tool.sh <verb> [flags...]
# Env overrides: GODOT_BIN, GODOT_APP.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT_APP="${GODOT_APP:-/Applications/Godot.app}"
GODOT_BIN="${GODOT_BIN:-}"
CACHE="$ROOT/.godot/global_script_class_cache.cfg"
IMPORT_LOG="${TMPDIR:-/tmp}/footballsim-custom-club-import.log"
OUT_FILE="$(mktemp "${TMPDIR:-/tmp}/footballsim-custom-club-out.XXXXXX")"
ERR_FILE="$(mktemp "${TMPDIR:-/tmp}/footballsim-custom-club-err.XXXXXX")"
trap 'rm -f "$OUT_FILE" "$ERR_FILE"' EXIT

json_error() {
	printf '{"ok":false,"error":"%s"}\n' "$1"
}

if [[ -z "$GODOT_BIN" ]]; then
	if [[ -x "${GODOT_APP}/Contents/MacOS/Godot" ]]; then
		GODOT_BIN="${GODOT_APP}/Contents/MacOS/Godot"
	elif command -v godot >/dev/null 2>&1; then
		GODOT_BIN="$(command -v godot)"
	elif command -v godot4 >/dev/null 2>&1; then
		GODOT_BIN="$(command -v godot4)"
	else
		json_error "Godot not found (set GODOT_BIN or GODOT_APP)"
		exit 1
	fi
fi

NEED_IMPORT=0
if [[ ! -f "$CACHE" ]]; then
	NEED_IMPORT=1
elif find "$ROOT/scripts" "$ROOT/ui" "$ROOT/scenes" -name '*.gd' -newer "$CACHE" \
	-print -quit 2>/dev/null | grep -q .; then
	NEED_IMPORT=1
fi

if [[ "$NEED_IMPORT" -eq 1 ]]; then
	if ! "$GODOT_BIN" --headless --path "$ROOT" --import >"$IMPORT_LOG" 2>&1; then
		json_error "Godot project import failed; see $IMPORT_LOG"
		tail -20 "$IMPORT_LOG" >&2 || true
		exit 1
	fi
fi

STATUS=0
if CUSTOM_CLUB_CLI_OUT="$OUT_FILE" "$GODOT_BIN" --headless --quiet --path "$ROOT" \
	--script res://tools/custom_club/cli.gd -- "$@" >/dev/null 2>"$ERR_FILE"; then
	STATUS=0
else
	STATUS=$?
fi

if [[ -s "$OUT_FILE" ]]; then
	cat "$OUT_FILE"
else
	printf '{"ok":false,"error":"Godot custom club CLI produced no output (exit %d)"}\n' "$STATUS"
	if [[ -s "$ERR_FILE" ]]; then
		tail -30 "$ERR_FILE" >&2 || true
	fi
	if [[ "$STATUS" -eq 0 ]]; then
		exit 1
	fi
fi
if [[ "$STATUS" -ne 0 && -s "$ERR_FILE" ]]; then
	cat "$ERR_FILE" >&2 || true
fi
exit "$STATUS"
