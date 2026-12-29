#!/usr/bin/env bash
# Everything the labs assume, printed with versions. Exit 1 on missing/broken tool.
set -uo pipefail
fail=0
check() {
  if command -v "$1" >/dev/null; then
    printf "ok   %-12s %s\n" "$1" "$($2 2>/dev/null | head -1)"
  else
    printf "MISS %-12s (install via scripts/setup.sh)\n" "$1"
    fail=1
  fi
}
check docker           "docker --version"
check "docker compose" "true" # placeholder line, real check below
if docker compose version >/dev/null 2>&1; then echo "ok   compose      $(docker compose version --short)"; else echo "MISS compose"; fail=1; fi
check colima    "colima version"
check kind      "kind version"
check kubectl   "kubectl version --client=true"
check helm      "helm version --short"
check terraform "terraform version"
check istioctl  "istioctl version"
check k9s       "k9s version --short"
check promtool  "promtool --version"
check uv        "uv --version"
check git       "git --version"

if ! docker info >/dev/null 2>&1; then echo "MISS docker-daemon (colima start)"; fail=1; fi
if command -v kubectl >/dev/null && kubectl get nodes >/dev/null 2>&1; then
  echo "ok   lab-cluster  $(kubectl get nodes -o name | wc -l | tr -d ' ') node(s)"
else
  echo "MISS lab-cluster (scripts/setup.sh or kind create cluster --config cluster/kind-multi.yaml --name lab)"
fi
exit $fail
