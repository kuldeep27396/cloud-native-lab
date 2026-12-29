#!/usr/bin/env bash
# Install Istio (default profile: istiod + ingress gateway), expose on :80 via
# kind's extraPortMappings, install Kiali + the bundled Prometheus addon.
set -euo pipefail
istioctl install --set profile=default -y
kubectl rollout status -n istio-system deploy/istiod --timeout=180s
kubectl rollout status -n istio-system deploy/istio-ingressgateway --timeout=180s

kubectl -n istio-system patch svc istio-ingressgateway --type='json' -p='[
  {"op":"replace","path":"/spec/type","value":"NodePort"},
  {"op":"replace","path":"/spec/ports/0/nodePort","value":30080}
]' || true

ISTIO_VERSION="$(istioctl version --short | head -1)"
kubectl apply -f "https://raw.githubusercontent.com/istio/istio/${ISTIO_VERSION}/samples/addons/kiali.yaml"
kubectl apply -f "https://raw.githubusercontent.com/istio/istio/${ISTIO_VERSION}/samples/addons/prometheus.yaml"
echo "==> Istio installed. Gateway: http://localhost (NodePort 30080)"
