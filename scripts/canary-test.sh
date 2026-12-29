#!/usr/bin/env bash
# Hit the gateway N times and report the v1/v2 split observed.
set -euo pipefail
N="${1:-200}"
declare -a counts=()
for i in $(seq 1 "$N"); do
  v=$(curl -s http://localhost/version | python3 -c 'import sys,json;print(json.load(sys.stdin)["version"])' 2>/dev/null || echo "ERR")
  counts+=("$v")
done
python3 - "$N" "${counts[@]}" <<'EOF'
import sys
from collections import Counter
n, vals = int(sys.argv[1]), sys.argv[2:]
for label, c in sorted(Counter(vals).items()):
    print(f"{label:>8}: {c:>4} ({100*c/n:.0f}%)")
EOF
