#!/usr/bin/env bash
# Deploy the full core stack with raw manifests (no Helm/Kustomize yet).
set -euo pipefail
cd "$(dirname "$0")/.."
# Namespace first — files in one dir apply in arbitrary order otherwise.
kubectl apply -f kubernetes/fundamentals/namespace.yaml
kubectl apply -f kubernetes/fundamentals/
kubectl apply -f kubernetes/workloads/
kubectl apply -f kubernetes/security/rbac.yaml
kubectl rollout status -n app deploy/api --timeout=180s
kubectl rollout status -n app statefulset/postgres --timeout=180s
kubectl wait -n app --for=condition=complete job/db-init --timeout=120s || kubectl -n app logs job/db-init
kubectl -n app port-forward svc/api 8080:80 >/dev/null 2>&1 &
echo $! > /tmp/lab-api-pf.pid
sleep 1
curl -sf http://localhost:8080/readyz && echo " <- api readyz"
