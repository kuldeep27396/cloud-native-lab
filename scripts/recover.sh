#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
SCN="${1:?usage: scripts/recover.sh <scenario-name>}"
TARGET="failures/${SCN}.yaml"
[ -f "$TARGET" ] || exit 1
kubectl delete --ignore-not-found -f "$TARGET"
echo "recovered: $SCN"
