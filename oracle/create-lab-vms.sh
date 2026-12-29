#!/usr/bin/env bash
# Create two Always Free A1 VMs (1 OCPU / 6GB each) + print the k3s join instructions.
# Requires: oci-cli authenticated (oci setup config), COMPARTMENT_OCID, SUBNET_OCID, SSH_KEY.
#
#   COMPARTMENT_OCID=ocid1.compartment... \
#   SUBNET_OCID=ocid1.subnet... \
#   SSH_KEY=~/.ssh/id_ed25519.pub \
#   oracle/create-lab-vms.sh
set -euo pipefail

: "${COMPARTMENT_OCID:?set COMPARTMENT_OCID (Console → Identity → Compartments)}"
: "${SUBNET_OCID:?set SUBNET_OCID (VCN wizard creates a public subnet)}"
: "${SSH_KEY:?set SSH_KEY path to your public key}"
SHAPE="VM.Standard.A1.Flex"   # Always Free. Do not change.

AD="${AD:-$(oci iam availability-domain list --compartment-id "$COMPARTMENT_OCID" \
  --query 'data[0].name' --raw-output)}"
IMAGE_OCID="$(oci compute image list --compartment-id "$COMPARTMENT_OCID" \
  --operating-system "Canonical Ubuntu" --operating-system-version "24.04 Minimal aarch64" \
  --shape "$SHAPE" --sort-by TIMECREATED --sort-order DESC \
  --query 'data[0].id' --raw-output)"

for NAME in lab-k3s-server lab-k3s-agent; do
  echo "==> creating $NAME"
  oci compute instance launch \
    --availability-domain "$AD" --compartment-id "$COMPARTMENT_OCID" \
    --shape "$SHAPE" --shape-config '{"ocpus":1,"memoryInGBs":6}' \
    --display-name "$NAME" --image-id "$IMAGE_OCID" \
    --subnet-id "$SUBNET_OCID" --assign-public-ip true \
    --ssh-authorized-keys-file "$SSH_KEY" --wait-for-state RUNNING \
    --query 'data.{id:id,"public ip":null}' --output table >/dev/null 2>&1 || true
done

echo "==> public IPs:"
oci compute instance list-vnics --compartment-id "$COMPARTMENT_OCID" \
  --query "data[].[ \"displayName\" , \"publicIp\" ]" --output table

cat <<'NEXT'
==> next (replace IPs):
  ssh ubuntu@<SERVER_IP> 'curl -sfL https://get.k3s.io | sh -s -- --disable traefik && sudo cat /var/lib/rancher/k3s/server/node-token'
  ssh ubuntu@<AGENT_IP> "curl -sfL https://get.k3s.io | K3S_URL=https://<SERVER_IP-INTERNAL>:6443 K3S_TOKEN=<TOKEN> sh -"
  # copy kubeconfig to your Mac:
  ssh ubuntu@<SERVER_IP> 'sudo cat /etc/rancher/k3s/k3s.yaml' > ~/.kube/oci-k3s
  sed -i '' 's/127.0.0.1/<SERVER_IP>/' ~/.kube/oci-k3s
  # open 6443 in the NSG/security list of the subnet (Console), then:
  KUBECONFIG=~/.kube/oci-k3s kubectl get nodes
NEXT
