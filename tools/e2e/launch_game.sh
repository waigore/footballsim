#!/usr/bin/env bash
# Reliably launch Football Sim on desktop.
# Detaches via macOS LaunchServices so agent shells cannot kill the process.
#
# Usage:
#   tools/e2e/launch_game.sh                 # launch (keep existing instance)
#   tools/e2e/launch_game.sh --restart       # quit existing, then launch
#   tools/e2e/launch_game.sh --clear-saves   # wipe saves/ only (keep custom data), launch
#   tools/e2e/launch_game.sh --clear-cache   # wipe cache/ + .godot, reimport, launch
#   tools/e2e/launch_game.sh --clear-all     # wipe all userdata + .godot, reimport, launch
#   tools/e2e/launch_game.sh -- --home=ARS --away=LIV
#
# Env overrides: GODOT_APP, GODOT_BIN
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP="${GODOT_APP:-/Applications/Godot.app}"
GODOT_BIN="${GODOT_BIN:-}"
USERDATA="${HOME}/Library/Application Support/Godot/app_userdata/Football Sim"
LOG="${TMPDIR:-/tmp}/footballsim-launch.log"
PIDFILE="${TMPDIR:-/tmp}/footballsim-launch.pid"

CLEAR_ALL=0
CLEAR_CACHE=0
CLEAR_SAVES=0
REIMPORT=0
RESTART=0
EXTRA=()

while [[ $# -gt 0 ]]; do
	case "$1" in
		--clear-all) CLEAR_ALL=1; REIMPORT=1; RESTART=1; shift ;;
		--clear-cache) CLEAR_CACHE=1; REIMPORT=1; RESTART=1; shift ;;
		--clear-saves) CLEAR_SAVES=1; RESTART=1; shift ;;
		--reimport) REIMPORT=1; shift ;;
		--restart) RESTART=1; shift ;;
		--) shift; EXTRA+=("$@"); break ;;
		-*)
			echo "unknown flag: $1 (pass game args after --)" >&2
			exit 2
			;;
		*) EXTRA+=("$1"); shift ;;
	esac
done

if [[ -z "$GODOT_BIN" ]]; then
	if [[ -x "${APP}/Contents/MacOS/Godot" ]]; then
		GODOT_BIN="${APP}/Contents/MacOS/Godot"
	elif command -v godot >/dev/null 2>&1; then
		GODOT_BIN="$(command -v godot)"
	else
		echo "Godot not found (set GODOT_APP or GODOT_BIN)" >&2
		exit 1
	fi
fi

# True only when a process uses --path <ROOT> as an exact path token.
running_pids() {
	ps -axo pid=,command= | awk -v root="$ROOT" '
	{
		line = $0
		sub(/^[[:space:]]*[0-9]+[[:space:]]+/, "", line)
		needle = "--path " root
		i = index(line, needle)
		if (i == 0) next
		c = substr(line, i + length(needle), 1)
		if (c == "" || c == " ") print $1
	}'
}

kill_existing() {
	local pids
	pids="$(running_pids || true)"
	[[ -z "$pids" ]] && return 0
	echo "stopping: $pids"
	# shellcheck disable=SC2086
	kill $pids 2>/dev/null || true
	sleep 1
	pids="$(running_pids || true)"
	if [[ -n "$pids" ]]; then
		# shellcheck disable=SC2086
		kill -9 $pids 2>/dev/null || true
		sleep 0.3
	fi
}

if [[ "$RESTART" -eq 1 ]]; then
	kill_existing
fi

if [[ "$CLEAR_ALL" -eq 1 ]]; then
	echo "clearing all userdata + .godot"
	rm -rf "$USERDATA" "$ROOT/.godot"
else
	if [[ "$CLEAR_CACHE" -eq 1 ]]; then
		echo "clearing cache/ + .godot"
		rm -rf "$USERDATA/cache" "$ROOT/.godot"
	fi
	if [[ "$CLEAR_SAVES" -eq 1 ]]; then
		USERDATA_DIR="$USERDATA" "$ROOT/tools/e2e/clear_saves.sh"
	fi
fi

CACHE="$ROOT/.godot/global_script_class_cache.cfg"
NEED_IMPORT=0

if [[ "$REIMPORT" -eq 1 || ! -f "$CACHE" ]]; then
	NEED_IMPORT=1
elif [[ "$ROOT/project.godot" -nt "$CACHE" ]]; then
	NEED_IMPORT=1
else
	for dir in scripts ui scenes autoload addons tools; do
		[[ -d "$ROOT/$dir" ]] || continue
		newer="$(find "$ROOT/$dir" -type f -name '*.gd' -newer "$CACHE" -print -quit 2>/dev/null || true)"
		if [[ -n "$newer" ]]; then
			NEED_IMPORT=1
			break
		fi
	done
fi

if [[ "$NEED_IMPORT" -eq 0 ]]; then
	while IFS= read -r rel; do
		[[ -n "$rel" ]] || continue
		if [[ ! -e "$ROOT/$rel" ]]; then
			NEED_IMPORT=1
			break
		fi
	done < <(sed -nE 's|.*"path"[[:space:]]*:[[:space:]]*"res://([^"]+)".*|\1|p' "$CACHE" 2>/dev/null || true)
fi

if [[ "$NEED_IMPORT" -eq 1 ]]; then
	echo "importing project cache…"
	"$GODOT_BIN" --headless --path "$ROOT" --import --quit >"$LOG" 2>&1 || {
		echo "import failed — see $LOG" >&2
		tail -40 "$LOG" >&2 || true
		exit 1
	}
	if [[ -f "$CACHE" ]]; then
		touch "$CACHE"
	fi
fi

: >"$LOG"
if [[ -d "$APP" ]]; then
	# LaunchServices detach — required; bare `godot &` dies with the agent shell.
	if [[ ${#EXTRA[@]} -gt 0 ]]; then
		open -na "$APP" --args --path "$ROOT" -- "${EXTRA[@]}"
	else
		open -na "$APP" --args --path "$ROOT"
	fi
else
	# Non-macOS / no .app: nohup + disown still beats a raw background job.
	if [[ ${#EXTRA[@]} -gt 0 ]]; then
		nohup "$GODOT_BIN" --path "$ROOT" -- "${EXTRA[@]}" >>"$LOG" 2>&1 &
	else
		nohup "$GODOT_BIN" --path "$ROOT" >>"$LOG" 2>&1 &
	fi
	disown || true
fi

# Confirm it stayed up (agent-shell background jobs fail this check).
alive=""
for _ in 1 2 3 4 5 6 7 8; do
	sleep 1
	alive="$(running_pids || true)"
	[[ -n "$alive" ]] && break
done

if [[ -z "$alive" ]]; then
	echo "launch failed — process exited" >&2
	[[ -s "$LOG" ]] && tail -40 "$LOG" >&2
	exit 1
fi

pid="$(echo "$alive" | head -1)"
echo "$pid" >"$PIDFILE"
echo "running pid=$pid"
echo "log=$LOG"
exit 0
