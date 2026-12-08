#!/usr/bin/env bash
# Hot CPU profiling on Android, with the same summary contract as desktop.
#
#   tools/profile/android.sh <scenario> [--backend auto|perfetto|remote] \
#       [--mode godot|scripting] [--seed N] [--out DIR] [--compare base.json] \
#       [--device SERIAL] [--port N] [--boot-delay SECONDS] \
#       [--list-scenarios] [--help]
#
# Tier 1 `perfetto` downloads the official Godot 4.7.x Perfetto APK template
# into a local cache, exports a temporary copy of export_presets.cfg (the
# committed Android Debug preset and the CI pipeline stay untouched), records a
# .pftrace via record_android_trace, and summarizes it with trace_processor.
# Tier 0 `remote` attaches the stock remote debugger over `adb reverse` when
# Perfetto is unavailable.
#
# Every backend writes <out>/run.json and <out>/summary.{json,md} through
# tools/profile/summarize.py, and --compare prints the before/after diff.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

SCENARIOS=(
  all-leagues-create busy-continue market-window match-watch goal-clip live
)
PACKAGE="com.waigore.footballsim.debug"
ACTIVITY="com.godot.game.GodotAppLauncher"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/footballsim-profile"
PROFILE_DIR="$ROOT/tools/profile"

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

adb_bin() {
  local candidate
  for candidate in "${ADB_BIN:-}" "${ANDROID_HOME:-}/platform-tools/adb" \
    "${ANDROID_SDK_ROOT:-}/platform-tools/adb" "$HOME/Library/Android/sdk/platform-tools/adb" \
    "$HOME/Android/Sdk/platform-tools/adb"; do
    if [[ -n "$candidate" && -x "$candidate" ]]; then echo "$candidate"; return; fi
  done
  if command -v adb >/dev/null 2>&1; then command -v adb; return; fi
  echo ""
}

fetch() {
  local url="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if command -v curl >/dev/null 2>&1; then
    curl -fL --retry 2 -o "$dest" "$url"
  elif command -v wget >/dev/null 2>&1; then
    wget -O "$dest" "$url"
  else
    return 1
  fi
}

GODOT="$(godot_bin)"
SCENARIO=""
BACKEND="auto"
MODE="godot"
SEED=""
OUT=""
COMPARE=""
DEVICE=""
PORT="6079"
BOOT_DELAY="3"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --list-scenarios) list_scenarios; exit 0 ;;
    --backend) BACKEND="${2:?--backend needs a value}"; shift 2 ;;
    --backend=*) BACKEND="${1#*=}"; shift ;;
    --mode) MODE="${2:?--mode needs a value}"; shift 2 ;;
    --mode=*) MODE="${1#*=}"; shift ;;
    --seed) SEED="${2:?--seed needs a value}"; shift 2 ;;
    --seed=*) SEED="${1#*=}"; shift ;;
    --out) OUT="${2:?--out needs a value}"; shift 2 ;;
    --out=*) OUT="${1#*=}"; shift ;;
    --compare) COMPARE="${2:?--compare needs a value}"; shift 2 ;;
    --compare=*) COMPARE="${1#*=}"; shift ;;
    --device) DEVICE="${2:?--device needs a value}"; shift 2 ;;
    --device=*) DEVICE="${1#*=}"; shift ;;
    --port) PORT="${2:?--port needs a value}"; shift 2 ;;
    --port=*) PORT="${1#*=}"; shift ;;
    --boot-delay) BOOT_DELAY="${2:?--boot-delay needs a value}"; shift 2 ;;
    --boot-delay=*) BOOT_DELAY="${1#*=}"; shift ;;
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
if [[ "$MODE" != "godot" && "$MODE" != "scripting" ]]; then
  echo "unknown mode '$MODE' (godot|scripting)" >&2
  exit 2
fi

ADB="$(adb_bin)"
if [[ -z "$ADB" ]]; then
  cat >&2 <<EOF
adb not found. Install Android platform-tools and set ANDROID_HOME (or ADB_BIN),
then re-run. Until then profile on desktop with the stock engine:
  tools/profile/desktop.sh $SCENARIO
EOF
  exit 1
fi
ADB_DIR="$(dirname "$ADB")"
ADB_CMD=("$ADB")
[[ -n "$DEVICE" ]] && ADB_CMD+=("-s" "$DEVICE")

if [[ "$BACKEND" == "auto" ]]; then
  BACKEND="perfetto"
fi
if [[ "$BACKEND" != "perfetto" && "$BACKEND" != "remote" ]]; then
  echo "unknown backend '$BACKEND' (auto|perfetto|remote)" >&2
  exit 2
fi
if [[ -z "$GODOT" ]]; then
  echo "Godot not found (set GODOT_BIN); it is only needed to export the APK" >&2
  exit 1
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="${OUT:-$ROOT/.godot/profile/android-$SCENARIO-$STAMP}"
mkdir -p "$OUT"
APK="$OUT/profile-debug.apk"

GAME_ARGS="--profile-scenario=$SCENARIO"
[[ -n "$SEED" ]] && GAME_ARGS="$GAME_ARGS --profile-seed=$SEED"

LOGCAT_PID=""
cleanup() {
  if [[ -n "$LOGCAT_PID" ]]; then kill "$LOGCAT_PID" 2>/dev/null || true; fi
  "${ADB_CMD[@]}" shell am force-stop "$PACKAGE" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

version_tag() {
  local raw major minor patch
  raw="$("$GODOT" --version 2>/dev/null | head -1)"
  if [[ -z "$raw" ]]; then echo ""; return; fi
  major="$(echo "$raw" | cut -d. -f1)"
  minor="$(echo "$raw" | cut -d. -f2)"
  patch="$(echo "$raw" | cut -d. -f3)"
  echo "${major}.${minor}.${patch}-stable"
}

ensure_template() {
  local tag="$1" dest="$CACHE/Godot_v${tag}_android_debug.perfetto.apk"
  if [[ ! -s "$dest" ]]; then
    local url="https://github.com/godotengine/godot/releases/download/${tag}/Godot_v${tag}_android_debug.perfetto.apk"
    echo "== download $url" >&2
    if ! fetch "$url" "$dest"; then
      cat >&2 <<EOF
Could not download the Perfetto template. Download it by hand:
  $url
save it as $dest and re-run, or use the remote debugger backend:
  tools/profile/android.sh $SCENARIO --backend remote
EOF
      exit 1
    fi
  fi
  echo "$dest"
}

ensure_trace_processor() {
  if [[ -n "${TRACE_PROCESSOR_BIN:-}" && -x "${TRACE_PROCESSOR_BIN}" ]]; then
    echo "$TRACE_PROCESSOR_BIN"; return
  fi
  local found=""
  found="$(command -v trace_processor || true)"
  [[ -z "$found" ]] && found="$(command -v trace_processor_shell || true)"
  if [[ -n "$found" ]]; then echo "$found"; return; fi
  local dest="$CACHE/trace_processor"
  if [[ ! -x "$dest" ]]; then
    echo "== download trace_processor" >&2
    fetch "https://get.perfetto.dev/trace_processor" "$dest" >&2 && chmod +x "$dest" || true
  fi
  if [[ -x "$dest" ]]; then echo "$dest"; else echo ""; fi
}

export_apk() {
  local template="$1" args="$2"
  echo "== export ($GAME_ARGS)" >&2
  python3 "$PROFILE_DIR/android_export.py" --godot "$GODOT" --path "$ROOT" \
    --template "$template" --extra-args="$args" --export-path "$APK"
}

install_apk() {
  echo "== install" >&2
  local log="$OUT/install.log"
  "${ADB_CMD[@]}" install -r --no-incremental "$APK" >"$log" 2>&1 || true
  if ! grep -q "Success" "$log"; then
    echo "install failed — the next launch would run the previous APK" >&2
    tail -5 "$log" >&2
    exit 1
  fi
}

start_logcat() {
  "${ADB_CMD[@]}" logcat -c >/dev/null 2>&1 || true
  "${ADB_CMD[@]}" logcat -v time -s godot:V >"$OUT/logcat.txt" 2>&1 &
  LOGCAT_PID=$!
}

start_app() {
  "${ADB_CMD[@]}" shell am force-stop "$PACKAGE" >/dev/null 2>&1 || true
  "${ADB_CMD[@]}" shell am start -n "$PACKAGE/$ACTIVITY" >/dev/null
}

record_perfetto() {
  local cfg="$PROFILE_DIR/perfetto_godot.cfg"
  [[ "$MODE" == "scripting" ]] && cfg="$PROFILE_DIR/perfetto_godot_scripting.cfg"
  local recorder="$CACHE/record_android_trace"
  if [[ ! -x "$recorder" ]]; then
    fetch "https://raw.githubusercontent.com/google/perfetto/main/tools/record_android_trace" \
      "$recorder" >/dev/null 2>&1 && chmod +x "$recorder" || true
  fi
  echo "== record ($MODE)" >&2
  if [[ -x "$recorder" ]]; then
    local serial_flag=""
    [[ -n "$DEVICE" ]] && serial_flag="-s $DEVICE"
    PATH="$ADB_DIR:$PATH" python3 "$recorder" -n $serial_flag \
      -c "$cfg" -o "$OUT/trace.pftrace" >&2
  else
    local device_trace="/data/misc/perfetto-traces/footballsim-profile.pftrace"
    "${ADB_CMD[@]}" shell perfetto -o "$device_trace" --txt -c - <"$cfg" >&2
    "${ADB_CMD[@]}" pull "$device_trace" "$OUT/trace.pftrace" >&2
    "${ADB_CMD[@]}" shell rm -f "$device_trace" >/dev/null 2>&1 || true
  fi
}

case "$BACKEND" in
  perfetto)
    TAG="$(version_tag)"
    if [[ -z "$TAG" ]]; then
      echo "could not read the Godot version from '$GODOT --version'" >&2
      exit 1
    fi
    TEMPLATE="$(ensure_template "$TAG")"
    export_apk "$TEMPLATE" "$GAME_ARGS"
    install_apk
    start_logcat
    start_app
    sleep "$BOOT_DELAY"
    if ! record_perfetto || [[ ! -s "$OUT/trace.pftrace" ]]; then
      cat >&2 <<EOF
Recording failed. The APK and logcat are kept in $OUT. Try the stock remote
debugger instead:
  tools/profile/android.sh $SCENARIO --backend remote
EOF
      exit 1
    fi
    kill "$LOGCAT_PID" 2>/dev/null || true
    LOGCAT_PID=""
    TP="$(ensure_trace_processor)"
    python3 "$PROFILE_DIR/perfetto.py" --trace "$OUT/trace.pftrace" \
      --logcat "$OUT/logcat.txt" --scenario "$SCENARIO" --mode "$MODE" \
      ${SEED:+--seed "$SEED"} ${TP:+--trace-processor "$TP"} --out "$OUT"
    ;;
  remote)
    "${ADB_CMD[@]}" reverse "tcp:$PORT" "tcp:$PORT" >/dev/null
    export_apk "" "$GAME_ARGS --remote-debug tcp://127.0.0.1:$PORT"
    install_apk
    START_CMD="$(printf '%q' "$ADB")"
    [[ -n "$DEVICE" ]] && START_CMD="$START_CMD -s $(printf '%q' "$DEVICE")"
    START_CMD="$START_CMD shell am force-stop $PACKAGE && $START_CMD shell am start -n $PACKAGE/$ACTIVITY"
    python3 "$PROFILE_DIR/collect_remote.py" --scenario "$SCENARIO" \
      --mode "$MODE" --platform android --port "$PORT" \
      ${SEED:+--seed "$SEED"} --out "$OUT" \
      --start-cmd "$START_CMD"
    ;;
esac

python3 "$PROFILE_DIR/summarize.py" --run "$OUT/run.json" --out "$OUT" \
  ${COMPARE:+--compare "$COMPARE"}