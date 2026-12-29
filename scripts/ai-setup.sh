#!/usr/bin/env bash
# Model download -> image build -> kind load -> deploy -> smoke test.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 ai-platform/download-model.py
docker build -f ai-platform/inference.Dockerfile -t incident-inference:1.0.0 .
kind load docker-image incident-inference:1.0.0 --name lab
kubectl -n app scale deploy/inference --replicas=0 2>/dev/null || true
kubectl apply -f ai-platform/deployment.yaml
kubectl rollout status -n app deploy/inference --timeout=420s
echo "==> inference ready. Test from a pod:"
echo '  kubectl -n app run curl --rm -i --image=curlimages/curl --restart=Never -- \'
echo '    curl -s http://inference:8080/v1/chat/completions -d "{...}"'
