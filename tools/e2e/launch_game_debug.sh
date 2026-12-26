#!/usr/bin/env bash
# Launch Football Sim on desktop in debug mode (capture + debug bridge).
# Wraps launch_game.sh; all launch logic lives there.
#
# Usage:
#   tools/e2e/launch_game_debug.sh                     # debug mode, bridge on :8765
#   tools/e2e/launch_game_debug.sh --restart
#   tools/e2e/launch_game_debug.sh --clear-cache
#   tools/e2e/launch_game_debug.sh --debug-port=9000
#   tools/e2e/launch_game_debug.sh -- --home=ARS --away=LIV
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PORT=8765
FLAGS=()
EXTRA=()

while [[ $# -gt 0 ]]; do
	case "$1" in
		--debug-port=*) PORT="${1#--debug-port=}"; shift ;;
		--clear-all|--clear-cache|--clear-saves|--reimport|--restart) FLAGS+=("$1"); shift ;;
		--) shift; EXTRA+=("$@"); break ;;
		-*)
			echo "unknown flag: $1 (pass game args after --)" >&2
			exit 2
			;;
		*) EXTRA+=("$1"); shift ;;
	esac
done

if ! [[ "$PORT" =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
	echo "bad --debug-port: $PORT" >&2
	exit 2
fi

"$HERE/launch_game.sh" ${FLAGS[@]+"${FLAGS[@]}"} -- --debug "--debug-port=$PORT" ${EXTRA[@]+"${EXTRA[@]}"}
echo "bridge=http://127.0.0.1:$PORT"
