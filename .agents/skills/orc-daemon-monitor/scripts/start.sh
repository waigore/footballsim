#!/usr/bin/env bash
# Start (or adopt) the agent-orc daemon outside the calling agent session.
# Exit 0 running (started or adopted); 2 setup error; 3 stacked daemons.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

ORC_HOME="$(orc_default_home)"
ORC_REPO_ROOT="$(cd "$(orc_default_repo_root)" && pwd)"
ORC_DIR="$ORC_REPO_ROOT/.orc"
PIDFILE="$ORC_DIR/agent-orc.pid"
LOG="$ORC_DIR/logs/daemon.out"
UNIT="${ORC_UNIT:-agent-orc-$(basename "$ORC_REPO_ROOT")}"
BIN="$ORC_HOME/.venv/bin/agent-orc"

[[ -x "$BIN" ]] || { echo "error: $BIN missing (uv sync in $ORC_HOME)" >&2; exit 2; }
mkdir -p "$ORC_DIR/logs"

if command -v loginctl >/dev/null 2>&1; then
  if [[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]]; then
    if loginctl enable-linger "$USER" 2>/dev/null; then
      echo "linger: enabled for $USER"
    else
      echo "warn: linger off and enable-linger failed; daemon stops when your last login session ends" >&2
    fi
  fi
fi

orc_collect_pids "$ORC_REPO_ROOT"
if (( ${#ORC_PIDS[@]} > 1 )); then
  echo "error: stacked daemons for $ORC_REPO_ROOT: ${ORC_PIDS[*]}" >&2
  ps -o pid,ppid,etime,args -p "$(IFS=,; echo "${ORC_PIDS[*]}")" >&2
  exit 3
fi
if (( ${#ORC_PIDS[@]} == 1 )); then
  echo "${ORC_PIDS[0]}" >"$PIDFILE"
  echo "adopted pid=${ORC_PIDS[0]} (ppid=$(ps -o ppid= -p "${ORC_PIDS[0]}" | orc_trim)) pidfile=$PIDFILE"
  exit 0
fi

wait_for_daemon() {
  local pid=""
  local _
  for _ in $(seq 1 20); do
    orc_collect_pids "$ORC_REPO_ROOT"
    if (( ${#ORC_PIDS[@]} == 1 )); then
      pid="${ORC_PIDS[0]}"
      if orc_is_agent_orc "$pid"; then
        echo "$pid" >"$PIDFILE"
        echo "started pid=$pid unit=$UNIT log=$LOG"
        return 0
      fi
    fi
    sleep 0.5
  done
  return 1
}

start_linux_systemd() {
  systemctl --user reset-failed "$UNIT" >/dev/null 2>&1 || true
  systemd-run --user --unit="$UNIT" --collect \
    -p KillMode=mixed -p TimeoutStopSec=90 \
    -p WorkingDirectory="$ORC_REPO_ROOT" \
    -p StandardOutput="append:$LOG" -p StandardError="append:$LOG" \
    /bin/bash -ic "exec '$BIN' --repo-root '$ORC_REPO_ROOT' --yes"
}

start_macos_launchd() {
  local uid plist path_env
  uid="$(id -u)"
  plist="${HOME}/Library/LaunchAgents/${UNIT}.plist"
  mkdir -p "${HOME}/Library/LaunchAgents"
  path_env="${PATH}:/opt/homebrew/bin:/usr/local/bin:${HOME}/.local/bin:${HOME}/.grok/bin:/usr/bin:/bin"
  python3 - "$plist" "$UNIT" "$ORC_REPO_ROOT" "$BIN" "$LOG" "$path_env" "$HOME" <<'PY'
import plistlib
import sys

plist, label, repo, binary, log, path_env, home = sys.argv[1:]
payload = {
    "Label": label,
    "WorkingDirectory": repo,
    "ProgramArguments": [
        "/bin/bash",
        "-lc",
        "exec '%s' --repo-root '%s' --yes" % (binary, repo),
    ],
    "RunAtLoad": False,
    "StandardOutPath": log,
    "StandardErrorPath": log,
    "EnvironmentVariables": {
        "HOME": home,
        "PATH": path_env,
        "ORC_REPO_ROOT": repo,
    },
}
with open(plist, "wb") as fh:
    plistlib.dump(payload, fh)
PY
  launchctl bootout "gui/${uid}/${UNIT}" >/dev/null 2>&1 || true
  launchctl bootstrap "gui/${uid}" "$plist"
  launchctl kickstart "gui/${uid}/${UNIT}" >/dev/null 2>&1 || true
}

start_detached_fallback() {
  python3 - "$BIN" "$ORC_REPO_ROOT" "$LOG" <<'PY'
import os
import sys

binary, repo, log = sys.argv[1:]
if os.fork() > 0:
    raise SystemExit(0)
os.setsid()
if os.fork() > 0:
    raise SystemExit(0)
os.chdir(repo)
fd = os.open(log, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o644)
os.dup2(fd, 1)
os.dup2(fd, 2)
devnull = os.open(os.devnull, os.O_RDONLY)
os.dup2(devnull, 0)
os.execv(binary, [binary, "--repo-root", repo, "--yes"])
PY
}

if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
  start_linux_systemd
elif [[ "$(uname -s)" == "Darwin" ]] && command -v launchctl >/dev/null 2>&1; then
  start_macos_launchd
else
  start_detached_fallback
fi

if wait_for_daemon; then
  exit 0
fi
echo "error: daemon not running after start; see: tail $LOG" >&2
if command -v systemctl >/dev/null 2>&1; then
  echo "hint: systemctl --user status $UNIT" >&2
fi
if [[ "$(uname -s)" == "Darwin" ]]; then
  echo "hint: launchctl print gui/$(id -u)/$UNIT" >&2
fi
exit 2
