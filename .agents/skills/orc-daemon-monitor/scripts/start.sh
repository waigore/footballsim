#!/usr/bin/env bash
# Start (or adopt) the agent-orc daemon outside the calling agent session.
# Exit 0 running (started or adopted); 2 setup error; 3 stacked daemons.
set -euo pipefail

ORC_HOME="${ORC_HOME:-$HOME/agent-orc}"
ORC_REPO_ROOT="$(cd "${ORC_REPO_ROOT:-$HOME/footballsim/h}" && pwd)"
ORC_DIR="$ORC_REPO_ROOT/.orc"
PIDFILE="$ORC_DIR/agent-orc.pid"
LOG="$ORC_DIR/logs/daemon.out"
UNIT="${ORC_UNIT:-agent-orc-$(basename "$ORC_REPO_ROOT")}"
BIN="$ORC_HOME/.venv/bin/agent-orc"

[[ -x "$BIN" ]] || { echo "error: $BIN missing (uv sync in $ORC_HOME)" >&2; exit 2; }
mkdir -p "$ORC_DIR/logs"

if [[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]]; then
  if loginctl enable-linger "$USER" 2>/dev/null; then
    echo "linger: enabled for $USER"
  else
    echo "warn: linger off and enable-linger failed; daemon stops when your last login session ends" >&2
  fi
fi

mapfile -t pids < <(pgrep -f -- "bin/agent-orc --repo-root $ORC_REPO_ROOT( |\$)" || true)
if (( ${#pids[@]} > 1 )); then
  echo "error: stacked daemons for $ORC_REPO_ROOT: ${pids[*]}" >&2
  ps -o pid,ppid,etime,args -p "$(IFS=,; echo "${pids[*]}")" >&2
  exit 3
fi
if (( ${#pids[@]} == 1 )); then
  echo "${pids[0]}" >"$PIDFILE"
  echo "adopted pid=${pids[0]} (ppid=$(ps -o ppid= -p "${pids[0]}" | tr -d ' ')) pidfile=$PIDFILE"
  exit 0
fi

systemctl --user reset-failed "$UNIT" >/dev/null 2>&1 || true
systemd-run --user --unit="$UNIT" --collect \
  -p KillMode=mixed -p TimeoutStopSec=90 \
  -p WorkingDirectory="$ORC_REPO_ROOT" \
  -p StandardOutput="append:$LOG" -p StandardError="append:$LOG" \
  /bin/bash -ic "exec '$BIN' --repo-root '$ORC_REPO_ROOT' --yes"

pid=""
for _ in $(seq 1 20); do
  pid="$(systemctl --user show "$UNIT" -p MainPID --value)"
  if [[ "$pid" != "0" && -r "/proc/$pid/cmdline" ]] && tr '\0' ' ' <"/proc/$pid/cmdline" | grep -q 'agent-orc --repo-root'; then
    echo "$pid" >"$PIDFILE"
    echo "started pid=$pid unit=$UNIT log=$LOG"
    exit 0
  fi
  sleep 0.5
done
echo "error: daemon not running after start; see: systemctl --user status $UNIT; tail $LOG" >&2
exit 2
