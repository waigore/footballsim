#!/usr/bin/env bash
# Run one market subsystem headless against a scratch save.
#
# Usage:
#   tools/market_sim/run.sh windows --date 2026-08-01
#   tools/market_sim/run.sh deal --inject clearance --json
#   tools/market_sim/run.sh ai --clubs 172 --days 365
#
# Every flag after the verb is passed to the CLI unchanged. The run exits 1 on
# a failed invariant, an injected failure, or an isolation drift.
#
# Env overrides: GODOT_BIN, GODOT_PATH
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
PROJECT="${GODOT_PATH:-$ROOT}"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
	echo "market_sim: godot not found (set GODOT_BIN)" >&2
	exit 127
fi

exec "$GODOT_BIN" --headless --path "$PROJECT" \
	--script res://tools/market_sim/cli.gd -- "$@"
