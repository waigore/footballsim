#!/usr/bin/env bash
# Deterministic custom club recipe for Waigore Athletic FC (WAI).
# Recreates, validates, saves, and verifies the club via tools/custom_club/club_tool.sh.
#
# Usage:
#   tools/custom_club/recipes/waigore_athletic_fc.sh [--dry-run | --out <path>] [--competition <id>] [--verify-competition <id>] [--no-verify]
#
# Options:
#   --dry-run                  Validate and print the save preview without writing to the store.
#   --out <path>               Export canonical club JSON to <path> instead of the store.
#   --competition <id>         Target competition id for validation (default: CH).
#   --verify-competition <id>  Competition id for verify (default: PL; see note below).
#   --no-verify                Skip the verify stage after saving to the store.
#   -h, --help                 Show this help text.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
TOOL="$ROOT/tools/custom_club/club_tool.sh"
CLUB_ID="c754917b-1ca7-473a-91e8-cb2f692a1a5d"
SQUAD_SEED=101
COMPETITION="CH"
VERIFY_COMPETITION="PL"
MODE="store"
OUT_PATH=""
VERIFY=1

usage() {
	sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
	case "$1" in
		--dry-run)
			if [[ "$MODE" == "out" ]]; then
				printf '%s\n' "error: --dry-run and --out are mutually exclusive" >&2
				exit 2
			fi
			MODE="dry-run"
			shift
			;;
		--out)
			if [[ "$MODE" == "dry-run" ]]; then
				printf '%s\n' "error: --dry-run and --out are mutually exclusive" >&2
				exit 2
			fi
			if [[ $# -lt 2 ]]; then
				printf '%s\n' "error: --out requires a path" >&2
				exit 2
			fi
			MODE="out"
			OUT_PATH="$2"
			shift 2
			;;
		--competition)
			if [[ $# -lt 2 ]]; then
				printf '%s\n' "error: --competition requires an id" >&2
				exit 2
			fi
			COMPETITION="$2"
			shift 2
			;;
		--verify-competition)
			if [[ $# -lt 2 ]]; then
				printf '%s\n' "error: --verify-competition requires an id" >&2
				exit 2
			fi
			VERIFY_COMPETITION="$2"
			shift 2
			;;
		--no-verify)
			VERIFY=0
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			printf '%s\n' "error: unknown option '$1'" >&2
			usage >&2
			exit 2
			;;
	esac
done

DRAFT_PATH=""
cleanup() {
	if [[ -n "$DRAFT_PATH" && -f "$DRAFT_PATH" ]]; then
		rm -f "$DRAFT_PATH"
	fi
}
trap cleanup EXIT

cd "$ROOT"

INIT_JSON="$("$TOOL" init \
	--id "$CLUB_ID" \
	--name "Waigore Athletic FC" \
	--stature contender \
	--nation AUS \
	--seed "$SQUAD_SEED" \
	--draft "user://custom_club_drafts/${CLUB_ID}.json" \
	--force)"

DRAFT_PATH="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["draft"])' "$INIT_JSON")"

"$TOOL" update --draft "$DRAFT_PATH" \
	--json '{"colours":{"away_kits":[{"shirt":"#1d428a","shorts":"#141a1f","pattern":"solid"},{"shirt":"#ffffff","shorts":"#141a1f","pattern":"solid"}]}}' \
	--set "identity.name=Waigore Athletic FC" \
	--set "identity.short=Waigore Athletic" \
	--set "identity.abbr=WAI" \
	--set "identity.nickname=The Waizers" \
	--set "identity.city=Sydney" \
	--set "identity.nation=AUS" \
	--set "colours.primary=#e51512" \
	--set "colours.shorts=#ffffff" \
	--set "colours.gk=#fdb913" \
	--set "colours.pattern=solid" \
	--set "stadium.name=Kintore Street" \
	--set "stadium.capacity=32000" \
	--set "manager.name=Waigore Hole" \
	--set "manager.nation=AUS" \
	--set "manager.date_of_birth=1987-03-30" \
	--set "manager.mentality=positive" \
	--set "manager.press_trigger=high" \
	--set "manager.marking=zonal" \
	--set "manager.risk=0.8" \
	--set "academy.facilities=4" \
	--set "academy.coaching=4" \
	--set "academy.mentoring=4" \
	--auto-colours on >/dev/null

# Apply style preset before overriding formation so the preset cannot revert 3-4-1-2.
"$TOOL" update --draft "$DRAFT_PATH" --style-preset high_press >/dev/null
"$TOOL" update --draft "$DRAFT_PATH" \
	--set "tactics.formation=3-4-1-2" \
	--set "tactics.style_aggression=0.8" >/dev/null

# Regenerate squad after stature and formation are finalized.
"$TOOL" squad --draft "$DRAFT_PATH" --regenerate --seed "$SQUAD_SEED" >/dev/null

"$TOOL" validate --draft "$DRAFT_PATH" --competition "$COMPETITION" >/dev/null

case "$MODE" in
	dry-run)
		"$TOOL" save --draft "$DRAFT_PATH" --dry-run
		;;
	out)
		"$TOOL" save --draft "$DRAFT_PATH" --out "$OUT_PATH"
		;;
	store)
		"$TOOL" save --draft "$DRAFT_PATH"
		if [[ "$VERIFY" -eq 1 ]]; then
			# Default verify uses PL (20 clubs) because verify.gd seeds scratch saves with LeagueRules.defaults().
			"$TOOL" verify --id "$CLUB_ID" --competition "$VERIFY_COMPETITION"
		fi
		;;
esac
