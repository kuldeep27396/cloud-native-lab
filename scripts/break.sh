#!/usr/bin/env bash
# scripts/break.sh <scenario> — apply one of failures/*.yaml
set -euo pipefail
cd "$(dirname "$0")/.."
SCN="${1:?usage: scripts/break.sh <scenario-name> (see failures/)}"
TARGET="failures/${SCN}.yaml"
[ -f "$TARGET" ] || { echo "no such scenario: $TARGET"; ls failures/*.yaml; exit 1; }
kubectl apply -f "$TARGET"
echo "broke: $SCN — investigate, then: scripts/recover.sh $SCN"
