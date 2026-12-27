#!/usr/bin/env bash
# Headless custom club CLI launcher.
# Usage: tools/custom_club/club_tool.sh <verb> [flags...]
# Env overrides: GODOT_BIN, GODOT_APP.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT_APP="${GODOT_APP:-/Applications/Godot.app}"
CACHE="$ROOT/.godot/global_script_class_cache.cfg"
IMPORT_LOG="${TMPDIR:-/tmp}/footballsim-custom-club-import.log"
OUT_FILE="$(mktemp "${TMPDIR:-/tmp}/footballsim-custom-club-out.XXXXXX")"
ERR_FILE="$(mktemp "${TMPDIR:-/tmp}/footballsim-custom-club-err.XXXXXX")"
trap 'rm -f "$OUT_FILE" "$ERR_FILE" "$IMPORT_LOG"' EXIT

if [[ -n "${GODOT_BIN:-}" ]]; then
	if [[ ! -x "$GODOT_BIN" ]]; then
		printf '%s\n' "Godot not found: GODOT_BIN=$GODOT_BIN is not executable" >&2
		exit 127
	fi
elif [[ -x "${GODOT_APP}/Contents/MacOS/Godot" ]]; then
	GODOT_BIN="${GODOT_APP}/Contents/MacOS/Godot"
elif command -v godot >/dev/null 2>&1; then
	GODOT_BIN="$(command -v godot)"
else
	printf '%s\n' "Godot not found (set GODOT_BIN or GODOT_APP, or put godot on PATH)" >&2
	exit 127
fi

NEED_IMPORT=0
if [[ ! -f "$CACHE" ]]; then
	NEED_IMPORT=1
elif find "$ROOT/scripts" "$ROOT/tools" -name '*.gd' -newer "$CACHE" \
	-print -quit 2>/dev/null | grep -q .; then
	NEED_IMPORT=1
fi

if [[ "$NEED_IMPORT" -eq 1 ]]; then
	"$GODOT_BIN" --headless --path "$ROOT" --import --quit >"$IMPORT_LOG" 2>&1
	IMPORT_STATUS=$?
	if [[ "$IMPORT_STATUS" -ne 0 ]]; then
		tail -20 "$IMPORT_LOG" >&2 || true
		exit 1
	fi
fi

"$GODOT_BIN" --headless --no-header --path "$ROOT" \
	--script res://tools/custom_club/cli.gd -- "$@" >"$OUT_FILE" 2>"$ERR_FILE"
STATUS=$?

PAYLOAD=""
while IFS= read -r line || [[ -n "$line" ]]; do
	if [[ "$line" == "CLUB_TOOL_JSON "* ]]; then
		PAYLOAD="${line#CLUB_TOOL_JSON }"
	else
		printf '%s\n' "$line" >&2
	fi
done < "$OUT_FILE"
if [[ -s "$ERR_FILE" ]]; then
	cat "$ERR_FILE" >&2 || true
fi

if [[ -n "$PAYLOAD" ]]; then
	printf '%s\n' "$PAYLOAD"
	exit "$STATUS"
fi

VERB=""
if [[ $# -gt 0 && "$1" != --* ]]; then
	VERB="$1"
fi
VERB_ESC="${VERB//\\/\\\\}"
VERB_ESC="${VERB_ESC//\"/\\\"}"
CODE="$STATUS"
if [[ "$CODE" -eq 0 ]]; then
	CODE=1
fi
printf '{"ok":false,"verb":"%s","errors":["Godot produced no result (exit %d); see stderr"],"warnings":[]}\n' "$VERB_ESC" "$STATUS"
exit "$CODE"
