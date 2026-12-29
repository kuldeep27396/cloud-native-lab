#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export KUBECONFIG="$HOME/.kube/oci-k3s"
kubectl wait --for=condition=Ready node/lab-k3s-server node/lab-k3s-agent --timeout=180s
make argocd-core ARGO_CORE=gitops/core-oci
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=300s

kubectl create namespace app --dry-run=client -o yaml | kubectl apply -f -
secret=$(kubectl -n app get secret postgres-secret --ignore-not-found -o name)
if [[ -z $secret ]]; then
  # Keep the password out of Git, command arguments and logs. Never rotate on a rerun.
  password=$(openssl rand -hex 24)
  kubectl -n app create secret generic postgres-secret --from-env-file=/dev/stdin <<EOF
POSTGRES_PASSWORD=$password
DATABASE_URL=postgresql+psycopg://postgres:$password@postgres:5432/incidents
EOF
  unset password
fi
kubectl apply -f gitops/application-github.yaml
kubectl -n argocd wait application/incident-platform-prod --for=jsonpath='{.status.sync.status}'=Synced --timeout=600s
kubectl -n argocd wait application/incident-platform-prod --for=jsonpath='{.status.health.status}'=Healthy --timeout=600s
kubectl -n argocd wait application/incident-platform-prod --for=jsonpath='{.status.operationState.phase}'=Succeeded --timeout=600s
kubectl get --raw /api/v1/namespaces/app/services/api:80/proxy/readyz | jq -e '.status == "ready"'
