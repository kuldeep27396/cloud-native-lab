#!/usr/bin/env bash
# Push the repo to the in-cluster git mirror the Argo CD Application watches.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> waiting for git-server"
kubectl -n argocd rollout status deploy/git-server --timeout=120s

kubectl -n argocd port-forward svc/git-server 9418:9418 >/dev/null 2>&1 &
PF_PID=$!
trap 'kill $PF_PID 2>/dev/null || true' EXIT
sleep 2

cd "$REPO_ROOT"
git commit --allow-empty -q -m "gitops: mirror sync $(date +%H:%M:%S)" || true
git push --force "git://127.0.0.1:9418/mirror.git" HEAD:refs/heads/main
echo "==> pushed main to in-cluster mirror; Argo CD will sync within ~3 min"
echo "==> watch: kubectl -n argocd get applications,argocd app? use kubectl -n argocd get applications"
