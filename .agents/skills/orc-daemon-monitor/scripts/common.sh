# Shared helpers for start.sh and tick.sh. Source from those scripts.
# Compatible with macOS bash 3.2 and Linux bash.

orc_script_dir() {
  cd "$(dirname "${BASH_SOURCE[0]}")" && pwd
}

orc_default_repo_root() {
  local script_dir repo
  script_dir="$(orc_script_dir)"
  repo="$(cd "$script_dir/../../../.." && pwd)"
  if [[ -n "${ORC_REPO_ROOT:-}" ]]; then
    printf '%s\n' "$ORC_REPO_ROOT"
    return 0
  fi
  if [[ -d "${HOME}/footballsim/h/.orc" ]]; then
    printf '%s\n' "${HOME}/footballsim/h"
    return 0
  fi
  printf '%s\n' "$repo"
}

orc_default_home() {
  if [[ -n "${ORC_HOME:-}" ]]; then
    printf '%s\n' "$ORC_HOME"
    return 0
  fi
  if [[ -x "${HOME}/agent-orc/.venv/bin/agent-orc" ]]; then
    printf '%s\n' "${HOME}/agent-orc"
    return 0
  fi
  if [[ -x "${HOME}/Documents/GitHub/agent-orc/.venv/bin/agent-orc" ]]; then
    printf '%s\n' "${HOME}/Documents/GitHub/agent-orc"
    return 0
  fi
  printf '%s\n' "${HOME}/agent-orc"
}

orc_collect_pids() {
  local repo="$1"
  local pid
  ORC_PIDS=()
  while IFS= read -r pid; do
    [[ -n "$pid" ]] || continue
    ORC_PIDS+=("$pid")
  done < <(pgrep -f -- "bin/agent-orc --repo-root ${repo}( |\$)" || true)
}

orc_cmdline() {
  local pid="$1"
  if [[ -r "/proc/${pid}/cmdline" ]]; then
    tr '\0' ' ' <"/proc/${pid}/cmdline"
    return 0
  fi
  ps -p "$pid" -o args= 2>/dev/null || true
}

orc_cwd() {
  local pid="$1"
  if [[ -e "/proc/${pid}/cwd" ]]; then
    readlink "/proc/${pid}/cwd" 2>/dev/null || true
    return 0
  fi
  lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | awk '/^n/ { print substr($0, 2); exit }'
}

orc_is_agent_orc() {
  local pid="$1"
  local cmd
  cmd="$(orc_cmdline "$pid")"
  [[ "$cmd" == *agent-orc* || "$cmd" == *agent_orc* ]]
}

orc_utc_now() {
  date -u '+%Y-%m-%d %H:%M:%S'
}

orc_utc_minutes_ago() {
  local mins="$1"
  if date -u -d "-${mins} min" '+%Y-%m-%d %H:%M:%S' >/dev/null 2>&1; then
    date -u -d "-${mins} min" '+%Y-%m-%d %H:%M:%S'
  else
    date -u -v-"${mins}"M '+%Y-%m-%d %H:%M:%S'
  fi
}

orc_utc_iso() {
  local stamp="$1"
  if date -u -d "$stamp" '+%Y-%m-%dT%H:%M:%SZ' >/dev/null 2>&1; then
    date -u -d "$stamp" '+%Y-%m-%dT%H:%M:%SZ'
  else
    date -u -j -f '%Y-%m-%d %H:%M:%S' "$stamp" '+%Y-%m-%dT%H:%M:%SZ'
  fi
}

orc_newest_artifact_epoch() {
  local dir="$1"
  if [[ ! -d "$dir" ]]; then
    return 0
  fi
  if find "$dir" -maxdepth 0 -printf '' >/dev/null 2>&1; then
    find "$dir" -type f -printf '%T@\n' 2>/dev/null | sort -n | tail -1
  else
    find "$dir" -type f -print0 2>/dev/null | xargs -0 stat -f '%m' 2>/dev/null | sort -n | tail -1
  fi
}

orc_loadavg() {
  if [[ -r /proc/loadavg ]]; then
    cut -d' ' -f1-3 /proc/loadavg
    return 0
  fi
  sysctl -n vm.loadavg 2>/dev/null | tr -d '{}' | awk '{ print $1, $2, $3 }'
}

orc_trim() {
  tr -d '[:space:]'
}
