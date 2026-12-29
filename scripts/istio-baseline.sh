#!/usr/bin/env bash
# Enable sidecars in the app namespace and install the versioned API resources.
set -euo pipefail
kubectl create ns app --dry-run=client -o yaml | kubectl apply -f -
kubectl label ns app istio-injection=enabled --overwrite
kubectl apply -f istio/versions-v1.yaml -f istio/versions-v2.yaml
kubectl apply -f istio/gateway/gateway.yaml -f istio/gateway/destination-rule.yaml -f istio/gateway/virtual-service.yaml
kubectl rollout status -n app deploy/api-v1 --timeout=180s
kubectl rollout status -n app deploy/api-v2 --timeout=180s
echo "==> baseline ready: curl -s http://localhost/version"
