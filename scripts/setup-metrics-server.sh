#!/usr/bin/env bash
# Metrics Server on kind requires --kubelet-insecure-tls (invalid kubelet certs).
set -euo pipefail
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null
helm repo update >/dev/null
helm upgrade --install metrics-server metrics-server/metrics-server \
  -n kube-system --set args[0]=--kubelet-insecure-tls
kubectl rollout status -n kube-system deploy/metrics-server --timeout=120s
sleep 10
kubectl top nodes || echo "metrics still warming up — retry in a minute"
