#!/usr/bin/env bash
# Hot CPU profiling on stock Godot 4.7 (desktop), with an optional Tracy tier.
#
#   tools/profile/desktop.sh <scenario> [--backend auto|remote|tracy] \
#       [--windowed|--headless] [--seed N] [--out DIR] [--compare base.json] \
#       [--list-scenarios] [--help]
#
# Tier 0 `remote` needs nothing but the stock Godot binary: it launches the game
# with --remote-debug and a pure-Python collector drives the built-in
# script/server profiler. Tier 2 `tracy` needs a locally built
# Tracy-instrumented Godot (GODOT_TRACY_BIN), tracy-capture and tracy-csvexport —
# when any of those is missing the wrapper prints the fallback command instead
# of failing halfway.
#
# Every backend writes <out>/run.json and <out>/summary.{json,md} through
# tools/profile/summarize.py, and --compare prints the before/after diff.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

SCENARIOS=(
  all-leagues-create busy-continue market-window match-watch goal-clip live
)

usage() {
  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
  echo
  echo "Scenarios:"
  for s in "${SCENARIOS[@]}"; do echo "  - $s"; done
}

list_scenarios() {
  for s in "${SCENARIOS[@]}"; do echo "$s"; done
}

godot_bin() {
  if [[ -n "${GODOT_BIN:-}" && -x "${GODOT_BIN}" ]]; then echo "$GODOT_BIN"; return; fi
  if [[ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
    echo "/Applications/Godot.app/Contents/MacOS/Godot"; return
  fi
  if command -v godot >/dev/null 2>&1; then command -v godot; return; fi
  echo ""
}

GODOT="$(godot_bin)"
[[ -n "$GODOT" ]] || { echo "Godot not found (set GODOT_BIN or GODOT_APP)" >&2; exit 1; }

SCENARIO=""
BACKEND="auto"
WINDOWED=0
SEED=""
OUT=""
COMPARE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --list-scenarios) list_scenarios; exit 0 ;;
    --backend) BACKEND="${2:?--backend needs a value}"; shift 2 ;;
    --backend=*) BACKEND="${1#*=}"; shift ;;
    --windowed) WINDOWED=1; shift ;;
    --headless) WINDOWED=0; shift ;;
    --seed) SEED="${2:?--seed needs a value}"; shift 2 ;;
    --seed=*) SEED="${1#*=}"; shift ;;
    --out) OUT="${2:?--out needs a value}"; shift 2 ;;
    --out=*) OUT="${1#*=}"; shift ;;
    --compare) COMPARE="${2:?--compare needs a value}"; shift 2 ;;
    --compare=*) COMPARE="${1#*=}"; shift ;;
    -*) echo "unknown flag: $1 (try --help)" >&2; exit 2 ;;
    *) SCENARIO="$1"; shift ;;
  esac
done

if [[ -z "$SCENARIO" ]]; then
  echo "missing scenario (try --list-scenarios)" >&2
  exit 2
fi
known=0
for s in "${SCENARIOS[@]}"; do [[ "$s" == "$SCENARIO" ]] && known=1; done
if [[ "$known" -ne 1 ]]; then
  echo "unknown scenario '$SCENARIO' (try --list-scenarios)" >&2
  exit 2
fi

if [[ "$BACKEND" == "auto" ]]; then
  if [[ -n "${GODOT_TRACY_BIN:-}" ]] && command -v tracy-capture >/dev/null 2>&1; then
    BACKEND="tracy"
  else
    BACKEND="remote"
  fi
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="${OUT:-$ROOT/.godot/profile/${SCENARIO}-${STAMP}}"
mkdir -p "$OUT"

GAME_ARGS=(--profile-scenario="$SCENARIO")
[[ -n "$SEED" ]] && GAME_ARGS+=(--profile-seed="$SEED")
ENGINE_ARGS=()
if [[ "$WINDOWED" -eq 1 ]]; then
  GAME_ARGS+=(--perf-hud)
else
  ENGINE_ARGS+=(--headless)
fi

echo "== profile $SCENARIO (backend=$BACKEND) -> $OUT"

case "$BACKEND" in
  remote)
    collector_args=()
    for flag in "${ENGINE_ARGS[@]}"; do collector_args+=("--engine-arg=$flag"); done
    python3 tools/profile/collect_remote.py \
      --scenario "$SCENARIO" --godot "$GODOT" --path "$ROOT" \
      ${SEED:+--seed "$SEED"} --out "$OUT" "${collector_args[@]}" \
      -- "${GAME_ARGS[@]}"
    ;;
  tracy)
    TRACY_GODOT="${GODOT_TRACY_BIN:-}"
    CAPTURE="${TRACY_CAPTURE_BIN:-$(command -v tracy-capture || true)}"
    CSVEXPORT="${TRACY_CSVEXPORT_BIN:-$(command -v tracy-csvexport || true)}"
    if [[ ! -x "$TRACY_GODOT" || -z "$CAPTURE" || -z "$CSVEXPORT" ]]; then
      cat >&2 <<EOF
The Tracy tier (deep native profiling) needs a locally built Godot with
profiler=tracy plus tracy-capture and tracy-csvexport. Set GODOT_TRACY_BIN and
TRACY_CAPTURE_BIN/TRACY_CSVEXPORT_BIN, or use the stock tier-0 profiler:
  tools/profile/desktop.sh $SCENARIO --backend remote
EOF
      exit 2
    fi
    echo "== tracy capture -> $OUT/trace.tracy"
    "$CAPTURE" -f -o "$OUT/trace.tracy" -s 180 &
    CAPTURE_PID=$!
    sleep 1
    GAME_CMD=("$TRACY_GODOT" --path "$ROOT")
    [[ "$WINDOWED" -eq 0 ]] && GAME_CMD+=(--headless)
    GAME_CMD+=(-- "${GAME_ARGS[@]}")
    "${GAME_CMD[@]}" >"$OUT/game.log" 2>&1 || true
    for _ in $(seq 1 20); do
      kill -0 "$CAPTURE_PID" 2>/dev/null || break
      sleep 0.5
    done
    kill "$CAPTURE_PID" 2>/dev/null || true
    wait "$CAPTURE_PID" 2>/dev/null || true
    if [[ ! -s "$OUT/trace.tracy" ]]; then
      echo "tracy-capture wrote no trace; is GODOT_TRACY_BIN a profiler=tracy build?" >&2
      exit 1
    fi
    "$CSVEXPORT" -e "$OUT/trace.tracy" >"$OUT/self.csv"
    "$CSVEXPORT" "$OUT/trace.tracy" >"$OUT/total.csv"
    python3 tools/profile/tracy.py --self-csv "$OUT/self.csv" \
      --total-csv "$OUT/total.csv" --log "$OUT/game.log" \
      --scenario "$SCENARIO" ${SEED:+--seed "$SEED"} --out "$OUT"
    ;;
  *)
    echo "unknown backend '$BACKEND' (auto|remote|tracy)" >&2
    exit 2
    ;;
esac

python3 tools/profile/summarize.py --run "$OUT/run.json" --out "$OUT" \
  ${COMPARE:+--compare "$COMPARE"}
