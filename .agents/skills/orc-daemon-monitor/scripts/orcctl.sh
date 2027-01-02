#!/usr/bin/env bash
# Thin wrapper around orcctl pre-populated with the resolved --repo-root.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
. "$SCRIPT_DIR/common.sh"

ORCCTL="$(orc_resolve_orcctl)" || exit 2
ORC_REPO_ROOT="$(cd "$(orc_default_repo_root)" && pwd)"

exec "$ORCCTL" --repo-root "$ORC_REPO_ROOT" "$@"
