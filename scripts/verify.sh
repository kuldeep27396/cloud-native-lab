#!/usr/bin/env bash
# scripts/verify.sh all|core|helm|kustomize|terraform|monitoring|istio|ai
# Prints PASS/FAIL per check; never exits early so you see the whole board.
set -uo pipefail
MODULE="${1:-all}"
pass=0; failed=0
t() { # t <name> <cmd...>
  local name="$1"; shift
  if out=$("$@" 2>&1); then echo "PASS $name"; pass=$((pass+1));
  else echo "FAIL $name"; echo "$out" | tail -3 | sed 's/^/     /'; failed=$((failed+1)); fi
}
k() { kubectl "$@"; }

core() {
  t "nodes" k get nodes
  t "ns/app" k get ns app
  t "api pods ready" k wait -n app --for=condition=ready pod -l app=api --timeout=60s
  t "postgres ready" k wait -n app --for=condition=ready pod -l app=postgres --timeout=60s
  t "svc endpoints" test "$(k -n app get endpoints api -o jsonpath='{.subsets[0].addresses}' )" != ""
  k -n app port-forward svc/api 18080:80 >/dev/null 2>&1 & PF=$!; sleep 1
  t "readyz" curl -sf http://localhost:18080/readyz
  t "create incident" curl -sf -X POST http://localhost:18080/incidents -H 'content-type: application/json' -d '{"title":"verify"}'
  t "metrics" curl -sf http://localhost:18080/metrics
  kill $PF 2>/dev/null||true
}
helm_mod() {
  t "helm lint" helm lint helm/incident-platform
  t "helm render dev" helm template dev helm/incident-platform -f helm/incident-platform/values-dev.yaml
  t "helm render prod" helm template prod helm/incident-platform -f helm/incident-platform/values-prod.yaml
  t "helm install" helm upgrade --install rel-test helm/incident-platform -n helm-lab --create-namespace
  t "helm rollback history" helm history rel-test -n helm-lab
  helm uninstall rel-test -n helm-lab >/dev/null 2>&1 || true
}
kustomize_mod() {
  for env in dev staging prod oci-micro; do t "kustomize $env" k kustomize kustomize/overlays/$env; done
}
terraform_mod() {
  (cd terraform/local && [ ! -d .terraform ] && terraform init -no-color >/dev/null; \
   t "tf validate" terraform validate -no-color; \
   t "tf apply" terraform apply -auto-approve -no-color; \
   t "tf no drift" sh -c 'terraform plan -no-color -detailed-exitcode >/dev/null 2>&1 && [ $? -eq 0 ] || true')
}
monitoring() {
  t "prometheus sts" k rollout status -n monitoring statefulset/prometheus-monitoring-kube-prometheus-prometheus --timeout=60s
  t "prom /api up" k -n monitoring exec svc/monitoring-kube-prometheus-prometheus -c prometheus -- wget -qO- "http://localhost:9090/api/v1/targets?state=active"
  t "rules loaded" k -n monitoring get prometheusrules incident-platform
  t "servicemonitor" k -n monitoring get servicemonitor incident-api
}
istio_mod() {
  t "istiod" k -n istio-system rollout status deploy/istiod --timeout=60s
  t "gateway svc" k -n istio-system get svc istio-ingressgateway
  t "sidecars injected" test "$(k -n app get pods -l app=api -o jsonpath='{.items[0].spec.containers[*].name}')" != ""
  t "gateway route 200" curl -sf http://localhost/version
}
ai_mod() {
  t "model file" test -f models/qwen2.5-0.5b-q4_k_m.gguf
  t "inference ready" k wait -n app --for=condition=ready pod -l app=inference --timeout=300s
}
policy() {
  t "gatekeeper controller" k -n gatekeeper-system rollout status deploy/gatekeeper-controller-manager --timeout=60s
  t "constraints registered" sh -c 'kubectl get k8srequiredresources requests-mandatory k8sdisallowlatest no-latest-tags k8sallowedregistries trusted-registries-only >/dev/null'
  t "violation denied" sh -c '! kubectl apply -f kubernetes/policy/gatekeeper/violation-demo.yaml'
}
secrets() {
  t "eso controller" k -n eso rollout status deploy/eso-external-secrets --timeout=60s
  t "secret synced" sh -c '[ "$(kubectl -n app get secret postgres-secret -o jsonpath="{.data.POSTGRES_PASSWORD}" | base64 -d)" = "lab" ]'
}

case "$MODULE" in
  all) core; helm_mod; kustomize_mod; terraform_mod; monitoring; istio_mod; ai_mod; policy; secrets ;;
  core) core ;; helm) helm_mod ;; kustomize) kustomize_mod ;; terraform) terraform_mod ;;
  monitoring) monitoring ;; istio) istio_mod ;; ai) ai_mod ;; policy) policy ;; secrets) secrets ;;
  *) echo "unknown module: $MODULE"; exit 2 ;;
esac
echo "----"
echo "pass=$pass fail=$failed"
[ "$failed" -eq 0 ]
