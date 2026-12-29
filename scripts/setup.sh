#!/usr/bin/env bash
# One-shot: tools -> colima -> multi-node kind cluster. Idempotent enough to re-run.
set -euo pipefail

echo "==> brew tools"
for pkg in colima docker docker-compose kind istioctl k9s prometheus; do
  brew list "$pkg" >/dev/null 2>&1 || brew install "$pkg"
done
command -v terraform >/dev/null || { brew tap hashicorp/tap; brew install hashicorp/tap/terraform; }

# The docker formula must not be shadowed by a podman alias symlink.
if [ -L /opt/homebrew/bin/docker ] && [ "$(readlink /opt/homebrew/bin/docker)" = "/opt/homebrew/opt/podman/bin/podman" ]; then
  echo "==> repointing docker symlink from podman to the docker CLI (podman stays as 'podman')"
  brew link --overwrite docker
fi

if ! docker info >/dev/null 2>&1; then
  echo "==> starting colima (4 cpu / 6GB / 60GB disk)"
  colima start --cpu 4 --memory 6 --disk 60
fi

if ! kind get clusters 2>/dev/null | grep -qx lab; then
  echo "==> creating 3-node kind cluster 'lab'"
  kind create cluster --config cluster/kind-multi.yaml
fi

kubectl cluster-info --context kind-lab >/dev/null
echo "==> done. Next: make test && make docker-up"
