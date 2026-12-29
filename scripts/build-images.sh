#!/usr/bin/env bash
# Build both API images (basic vs optimized) and the inference image if the model exists.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> basic image (teaching comparison)"
docker build -f docker/Dockerfile.basic -t incident-api:basic .
echo "==> optimized image"
docker build -f docker/Dockerfile -t incident-api:1.0.0 .
docker tag incident-api:1.0.0 incident-api:2.0.0 # same bits; version travels via env var
docker images | grep incident-api

if [ -f models/qwen2.5-0.5b-q4_k_m.gguf ]; then
  echo "==> inference image"
  docker build -f ai-platform/inference.Dockerfile -t incident-inference:1.0.0 .
fi

if kind get clusters 2>/dev/null | grep -qx lab; then
  echo "==> kind load"
  kind load docker-image incident-api:1.0.0 incident-api:2.0.0 --name lab
  docker image inspect incident-inference:1.0.0 >/dev/null 2>&1 && kind load docker-image incident-inference:1.0.0 --name lab || true
fi
