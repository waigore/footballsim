#!/usr/bin/env bash
# Start (or adopt) the agent-orc daemon via `orcctl daemon start --adopt`.
# Exit 0 running (started or adopted); 1 failed/unhealthy; 2 setup/usage error; 3 stacked daemons.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

ORCCTL="$(orc_resolve_orcctl)" || exit 2
ORC_REPO_ROOT="$(cd "$(orc_default_repo_root)" && pwd)"

if command -v loginctl >/dev/null 2>&1; then
  if [[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null || true)" != "yes" ]]; then
    if loginctl enable-linger "$USER" 2>/dev/null; then
      echo "linger: enabled for $USER"
    else
      echo "warn: linger off and enable-linger failed; daemon stops when your last login session ends" >&2
    fi
  fi
fi

if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
  UNIT="agent-orc-$(orc_daemon_slug "$ORC_REPO_ROOT")"
  systemctl --user reset-failed "$UNIT" >/dev/null 2>&1 || true
fi

for extra_dir in /opt/homebrew/bin /usr/local/bin "${HOME}/.local/bin" "${HOME}/.grok/bin"; do
  if [[ -d "$extra_dir" ]]; then
    case ":${PATH}:" in
      *":${extra_dir}:"*) ;;
      *) PATH="${PATH}:${extra_dir}" ;;
    esac
  fi
done
export PATH

set +e
out="$("$ORCCTL" --repo-root "$ORC_REPO_ROOT" --json daemon start --adopt "$@")"
rc=$?
set -e

python3 - "$rc" "$ORC_REPO_ROOT" "$out" <<'PY'
import json
import subprocess
import sys

rc = int(sys.argv[1])
repo = sys.argv[2]
raw = sys.argv[3]

try:
    data = json.loads(raw)
except (json.JSONDecodeError, ValueError):
    stream = sys.stdout if rc == 0 else sys.stderr
    if raw:
        stream.write(raw if raw.endswith("\n") else raw + "\n")
    raise SystemExit(rc)

for w in data.get("warnings") or []:
    print(f"warn: {w}", file=sys.stderr)

if rc == 0:
    pid = data.get("pid")
    host = data.get("host")
    port = data.get("port")
    endpoint = f"{host}:{port}" if host and port is not None else (host or "unknown")
    if data.get("adopted"):
        version = data.get("version") or "unknown"
        repo_out = data.get("repo_root") or repo
        print(f"adopted pid={pid} host={endpoint} version={version} repo={repo_out}")
    else:
        backend = data.get("backend") or "unknown"
        unit = data.get("unit") or data.get("label") or "none"
        log = data.get("log") or "unknown"
        print(f"started pid={pid} backend={backend} unit={unit} host={endpoint} log={log}")
    raise SystemExit(0)

if rc == 3:
    pids = [str(p) for p in (data.get("pids") or [])]
    print(f"error: stacked daemons for {repo}: {' '.join(pids)}", file=sys.stderr)
    if pids:
        proc = subprocess.run(
            ["ps", "-o", "pid,ppid,etime,args", "-p", ",".join(pids)],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.stdout:
            sys.stderr.write(proc.stdout)
        if proc.stderr:
            sys.stderr.write(proc.stderr)
    raise SystemExit(3)

error = data.get("error") or f"daemon start failed (exit {rc})"
print(f"error: {error}", file=sys.stderr)
tail = data.get("tail") or ""
if tail:
    log = data.get("log") or "daemon.out"
    print(f"--- daemon.out tail ({log}) ---", file=sys.stderr)
    sys.stderr.write(tail if tail.endswith("\n") else tail + "\n")
raise SystemExit(rc)
PY
