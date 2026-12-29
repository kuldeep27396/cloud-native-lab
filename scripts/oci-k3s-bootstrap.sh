#!/usr/bin/env bash
# Install a two-node k3s cluster on the OCI lab VMs and wire your kubeconfig.
#   SERVER_IP=<server> AGENT_IP=<worker> scripts/oci-k3s-bootstrap.sh
set -euo pipefail
SERVER_IP="${SERVER_IP:?set SERVER_IP}"
AGENT_IP="${AGENT_IP:?set AGENT_IP}"
KEY="${KEY:-$HOME/.ssh/id_ed25519}"
cd "$(dirname "$0")"
server() { ssh -o BatchMode=yes -i "$KEY" "ubuntu@$SERVER_IP" "$@"; }
agent() { ssh -o BatchMode=yes -i "$KEY" "ubuntu@$AGENT_IP" "$@"; }
[[ $SERVER_IP =~ ^[0-9.]+$ && $AGENT_IP =~ ^[0-9.]+$ && $SERVER_IP != "$AGENT_IP" ]]
server 'sudo bash -s -- server' < oci-node.sh
agent 'sudo bash -s -- agent' < oci-node.sh

echo "==> k3s server on $SERVER_IP (tls-san includes the public IP)"
server "set -o pipefail; curl -fsSL https://get.k3s.io | sh -s - server --disable traefik --disable servicelb --disable metrics-server --tls-san $SERVER_IP"
server 'sudo systemctl start k3s'

umask 077
mkdir -p "$HOME/.kube"
config=$(mktemp "$HOME/.kube/oci-k3s.XXXXXX")
trap 'rm -f "$config"' EXIT
server 'sudo cat /etc/rancher/k3s/k3s.yaml' | sed "s/127.0.0.1/$SERVER_IP/" > "$config"
kubectl --kubeconfig "$config" wait --for=condition=Ready node/lab-k3s-server --timeout=180s
private=$(kubectl --kubeconfig "$config" get node lab-k3s-server -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}')
[[ $private =~ ^10\.0\.1\.[0-9]+$ ]]
mv "$config" "$HOME/.kube/oci-k3s"

echo "==> join over the private subnet; send the token via SSH stdin"
server 'sudo cat /var/lib/rancher/k3s/server/node-token' |
  agent "set -eo pipefail; read -r K3S_TOKEN; export K3S_TOKEN; curl -fsSL https://get.k3s.io | K3S_URL=https://$private:6443 sh -"
export KUBECONFIG="$HOME/.kube/oci-k3s"
kubectl wait --for=create node/lab-k3s-agent --timeout=180s
kubectl wait --for=condition=Ready node/lab-k3s-agent --timeout=180s
kubectl get nodes -o wide
