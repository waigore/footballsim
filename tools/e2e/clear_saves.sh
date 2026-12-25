#!/usr/bin/env bash
# Clear Football Sim save data while preserving user custom content
# (custom_clubs/, custom_competitions/) and prefs.cfg.
#
# Usage:
#   tools/e2e/clear_saves.sh              # clear saves/ only
#   tools/e2e/clear_saves.sh --cache      # clear saves/ and cache/
#   tools/e2e/clear_saves.sh --debug      # clear saves/ and debug/incidents/
#   tools/e2e/clear_saves.sh --all        # clear saves/, cache/, and debug/incidents/
#   tools/e2e/clear_saves.sh --dry-run    # show what would be removed without deleting
#
# Env override: USERDATA_DIR
set -euo pipefail

detect_userdata() {
	if [[ -n "${USERDATA_DIR:-}" ]]; then
		printf '%s\n' "$USERDATA_DIR"
		return
	fi
	case "$(uname -s)" in
		Darwin)
			printf '%s\n' "${HOME}/Library/Application Support/Godot/app_userdata/Football Sim"
			;;
		Linux)
			printf '%s\n' "${XDG_DATA_HOME:-${HOME}/.local/share}/godot/app_userdata/Football Sim"
			;;
		MINGW*|MSYS*|CYGWIN*)
			printf '%s\n' "${APPDATA}/Godot/app_userdata/Football Sim"
			;;
		*)
			printf '%s\n' "${HOME}/.local/share/godot/app_userdata/Football Sim"
			;;
	esac
}

usage() {
	cat <<'EOF'
Usage: tools/e2e/clear_saves.sh [OPTIONS]

Clears Football Sim save data while always preserving:
  - custom_clubs/
  - custom_competitions/
  - prefs.cfg

Options:
  --cache      Also clear cache/ (SQLite seed working copies)
  --debug      Also clear debug/incidents/
  --all        Clear saves/, cache/, and debug/incidents/
  -n, --dry-run  Print what would be deleted without removing anything
  -h, --help   Show this help
EOF
}

CLEAR_CACHE=0
CLEAR_DEBUG=0
DRY_RUN=0

while [[ $# -gt 0 ]]; do
	case "$1" in
		--cache) CLEAR_CACHE=1; shift ;;
		--debug) CLEAR_DEBUG=1; shift ;;
		--all) CLEAR_CACHE=1; CLEAR_DEBUG=1; shift ;;
		-n|--dry-run) DRY_RUN=1; shift ;;
		-h|--help) usage; exit 0 ;;
		*)
			echo "unknown option: $1 (try --help)" >&2
			exit 2
			;;
	esac
done

USERDATA="$(detect_userdata)"

if [[ ! -d "$USERDATA" ]]; then
	echo "userdata directory does not exist: $USERDATA"
	exit 0
fi

TARGETS=("saves")
[[ "$CLEAR_CACHE" -eq 1 ]] && TARGETS+=("cache")
[[ "$CLEAR_DEBUG" -eq 1 ]] && TARGETS+=("debug/incidents")

removed=0
for rel in "${TARGETS[@]}"; do
	path="${USERDATA}/${rel}"
	if [[ -e "$path" ]]; then
		if [[ "$DRY_RUN" -eq 1 ]]; then
			echo "[dry-run] would remove: $path"
		else
			rm -rf "$path"
			echo "removed: $path"
		fi
		removed=$((removed + 1))
	else
		echo "not present: $path"
	fi
done

echo "preserved: custom_clubs/, custom_competitions/, prefs.cfg"
if [[ "$DRY_RUN" -eq 1 ]]; then
	echo "dry-run complete ($removed target(s) matched)"
fi
