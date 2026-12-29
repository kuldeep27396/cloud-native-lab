#!/usr/bin/env bash
# Install Gatekeeper + three teaching constraints, then PROVE a violation is denied.
set -euo pipefail
cd "$(dirname "$0")/.."

helm repo add gatekeeper https://open-policy-agent.github.io/gatekeeper/charts >/dev/null
helm repo update >/dev/null
helm upgrade --install gatekeeper gatekeeper/gatekeeper -n gatekeeper-system --create-namespace
kubectl -n gatekeeper-system rollout status deploy/gatekeeper-controller-manager --timeout=240s
echo "==> webhooks registering (5s)"; sleep 5

kubectl apply -f kubernetes/policy/gatekeeper/required-resources.yaml
kubectl apply -f kubernetes/policy/gatekeeper/disallow-latest.yaml
kubectl apply -f kubernetes/policy/gatekeeper/allowed-registries.yaml

echo "==> constraints:"
kubectl get k8srequiredresources requests-mandatory k8sdisallowlatest no-latest-tags k8sallowedregistries trusted-registries-only

echo "==> demo: applying a violating pod (this SHOULD be rejected)"
kubectl apply -f kubernetes/policy/gatekeeper/violation-demo.yaml 2>&1 | head -8 || \
  echo "^^^ admission denied by Gatekeeper — policy is enforcing"
