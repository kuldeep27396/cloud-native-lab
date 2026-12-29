#!/usr/bin/env bash
# usage: scripts/secrets-setup.sh [vault|akeyless]
# Installs ESO once, then wires the chosen backend to the SAME target Secret
# (postgres-secret) the app already reads — zero application changes.
set -euo pipefail
cd "$(dirname "$0")/.."
PROVIDER="${1:-vault}"

helm repo add external-secrets https://charts.external-secrets.io >/dev/null
helm repo update >/dev/null
helm upgrade --install eso external-secrets/external-secrets -n eso --create-namespace
kubectl -n eso rollout status deploy/eso-external-secrets --timeout=240s

if [ "$PROVIDER" = "vault" ]; then
  kubectl apply -f kubernetes/policy/secrets/vault-dev.yaml
  kubectl -n vault rollout status deploy/vault-dev --timeout=180s
  # ESO takes ownership of postgres-secret — remove the manifest-created one first
  kubectl -n app delete secret postgres-secret --ignore-not-found
  kubectl apply -f kubernetes/policy/secrets/external-secret.yaml
else
  echo "==> Akeyless one-time setup (console.akeyless.io, free tier):"
  echo "    1. Auth Methods -> API Key  -> gives Access ID (p-xxx) + Access Key"
  echo "    2. Secrets & Keys -> Static Secret /incident-platform = JSON:"
  echo '       {"POSTGRES_PASSWORD":"lab","DATABASE_URL":"postgresql+psycopg://postgres:lab@postgres:5432/incidents"}'
  if [ -z "${AKEYLESS_ACCESS_ID:-}" ] || [ -z "${AKEYLESS_ACCESS_KEY:-}" ]; then
    echo "    3. export AKEYLESS_ACCESS_ID=... AKEYLESS_ACCESS_KEY=... and re-run"
    exit 0
  fi
  kubectl -n app create secret generic akeyless-secret-creds \
    --from-literal=access-id="$AKEYLESS_ACCESS_ID" \
    --from-literal=access-key="$AKEYLESS_ACCESS_KEY" \
    --dry-run=client -o yaml | kubectl apply -f -
  kubectl -n app delete secret postgres-secret --ignore-not-found
  kubectl apply -f kubernetes/policy/secrets/akeyless-secret-store.yaml
  kubectl apply -f kubernetes/policy/secrets/external-secret-akeyless.yaml
fi

echo "==> waiting for ESO to reconcile"
sleep 8
VAL=$(kubectl -n app get secret postgres-secret -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d)
[ "$VAL" = "lab" ] && echo "PASS: postgres-secret synced from $PROVIDER (POSTGRES_PASSWORD=lab)" || \
  { echo "FAIL: secret value '$VAL'"; kubectl -n app describe externalsecret postgres-secret-eso | tail -8; exit 1; }

kubectl -n app rollout restart deploy/api
kubectl -n app rollout status deploy/api --timeout=120s
echo "==> app restarted, reading the ESO-owned secret. Done."
