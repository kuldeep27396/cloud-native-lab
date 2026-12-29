#!/usr/bin/env bash
# Install a two-node k3s cluster on the OCI lab VMs and wire your kubeconfig.
#   SERVER_IP=129.225.71.125 AGENT_IP=129.203.1.102 scripts/oci-k3s-bootstrap.sh
set -euo pipefail
SERVER_IP="${SERVER_IP:?set SERVER_IP}"
AGENT_IP="${AGENT_IP:?set AGENT_IP}"
KEY="${KEY:-$HOME/.ssh/id_ed25519}"
SSH="ssh -o StrictHostKeyChecking=no -i $KEY ubuntu@$SERVER_IP"
AGENT="ssh -o StrictHostKeyChecking=no -i $KEY ubuntu@$AGENT_IP"

echo "==> k3s server on $SERVER_IP (tls-san includes the public IP)"
$SSH "curl -sfL https://get.k3s.io | sh -s - --tls-san $SERVER_IP"
echo "==> waiting for server api"; sleep 20
TOKEN=$($SSH 'sudo cat /var/lib/rancher/k3s/server/node-token')

echo "==> agent joins from $AGENT_IP (lab shortcut: public IP; prod clusters join via private IPs)"
$AGENT "curl -sfL https://get.k3s.io | K3S_URL=https://$SERVER_IP:6443 K3S_TOKEN=$TOKEN sh -"

echo "==> kubeconfig -> ~/.kube/oci-k3s"
$SSH 'sudo cat /etc/rancher/k3s/k3s.yaml' > ~/.kube/oci-k3s
sed -i '' "s/127.0.0.1/$SERVER_IP/" ~/.kube/oci-k3s
KUBECONFIG=~/.kube/oci-k3s kubectl get nodes -o wide
