#!/usr/bin/env bash
# Fetch the pinned Alloy jar used by tools/constraints/check_alloy.py (matches CI tier2).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${ALLOY_JAR:-$ROOT/.gd-tools/alloy.jar}"
ALLOY_VERSION="${ALLOY_VERSION:-6.2.0}"
ALLOY_URL="${ALLOY_URL:-https://github.com/AlloyTools/org.alloytools.alloy/releases/download/v${ALLOY_VERSION}/org.alloytools.alloy.dist.jar}"
ALLOY_SHA256="${ALLOY_SHA256:-6b8c1cb5bc93bedfc7c61435c4e1ab6e688a242dc702a394628d9a9801edb78d}"

mkdir -p "$(dirname "$OUT")"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
curl -fsSL -o "$tmp" "$ALLOY_URL"
echo "${ALLOY_SHA256}  ${tmp}" | shasum -a 256 -c -
mv "$tmp" "$OUT"
trap - EXIT
echo "alloy ${ALLOY_VERSION} -> ${OUT}"
