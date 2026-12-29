#!/usr/bin/env bash
# Create the Always-Free lab VMs. Strategy:
#   1. Try A1 Flex 1 OCPU/6GB (best) with a capacity retry loop (~10 min).
#   2. If hyderabad has no A1 capacity, fall back to 2x E2.1.Micro (1GB) so a
#      real two-node k3s still exists today. Micros are separately Always Free.
# Prints k3s join instructions + public IPs at the end.
#
#   COMPARTMENT_OCID=ocid1.compartment... SUBNET_OCID=ocid1.subnet... \
#   SSH_KEY=~/.ssh/id_ed25519.pub oracle/create-lab-vms.sh
set -uo pipefail
export SUPPRESS_LABEL_WARNING=True

: "${COMPARTMENT_OCID:?set COMPARTMENT_OCID}"
: "${SUBNET_OCID:?set SUBNET_OCID}"
: "${SSH_KEY:?set SSH_KEY}"
SSH_KEY="${SSH_KEY/#\~/$HOME}" # env-passed paths keep the literal tilde; OCI CLI won't expand it
[ -f "$SSH_KEY" ] || { echo "SSH key not found: $SSH_KEY"; exit 1; }
RETRY_MAX="${RETRY_MAX:-5}"     # attempts for A1 before falling back to micros
RETRY_SLEEP="${RETRY_SLEEP:-100}"
AD="$(oci iam availability-domain list --compartment-id "$COMPARTMENT_OCID" \
  --query 'data[0].name' --raw-output)"

image_for() { # image_for <shape>
  oci compute image list --compartment-id "$COMPARTMENT_OCID" \
    --operating-system "Canonical Ubuntu" \
    --operating-system-version "$([ "$1" = "VM.Standard.E2.1.Micro" ] && echo "24.04 Minimal" || echo "24.04 Minimal aarch64")" \
    --shape "$1" --sort-by TIMECREATED --sort-order DESC \
    --query 'data[0].id' --raw-output
}

launch() { # launch <name> <shape> <shape-config-json>  -> instance OCID or "CAPACITY"
  local name="$1" shape="$2" config="$3" image ocid
  image=$(image_for "$shape")
  for _ in $(seq 1 "$RETRY_MAX"); do
    out=$(oci compute instance launch --availability-domain "$AD" \
      --compartment-id "$COMPARTMENT_OCID" --shape "$shape" \
      --shape-config "$config" --display-name "$name" --image-id "$image" \
      --subnet-id "$SUBNET_OCID" --assign-public-ip true \
      --ssh-authorized-keys-file "$SSH_KEY" \
      --query 'data.id' --raw-output 2>&1) \
      && echo "$out" | grep -q "ocid1.instance" \
      && { echo "$out"; return 0; }
    if echo "$out" | grep -q "Out of host capacity"; then
      echo "  $name: no $shape capacity, retry in ${RETRY_SLEEP}s" >&2
      sleep "$RETRY_SLEEP"
    else
      echo "  $name: launch failed:" >&2; echo "$out" >&2; return 1
    fi
  done
  echo "CAPACITY"
}

wait_running() { # wait_running <ocid> -> "state|ip"
  local ocid="$1" i state ip
  for i in $(seq 1 60); do
    state=$(oci compute instance get --instance-id "$ocid" \
      --query 'data."lifecycle-state"' --raw-output 2>/dev/null || echo "?")
    [ "$state" = "RUNNING" ] && break
    sleep 5
  done
  ip=$(oci compute instance list-vnics --compartment-id "$COMPARTMENT_OCID" \
    --instance-id "$ocid" --query 'data[0]."public-ip"' --raw-output 2>/dev/null || echo "?")
  echo "$state|$ip"
}

try_pair() { # try_pair <shape> <config> ; sets SERVER / AGENT globals on success
  echo "==> trying $1 ..." >&2
  SERVER=$(launch lab-k3s-server "$1" "$2"); [ "$SERVER" = "CAPACITY" ] && return 1
  AGENT=$(launch lab-k3s-agent "$1" "$2")
  if [ "$AGENT" = "CAPACITY" ]; then
    echo "  server got capacity but agent did not; terminating server to retry later" >&2
    oci compute instance terminate --instance-id "$SERVER" --force --wait-for-state TERMINATED >/dev/null 2>&1 || true
    return 1
  fi
  return 0
}

SHAPE_USED=""
if try_pair "VM.Standard.A1.Flex" '{"ocpus":1,"memoryInGBs":6}'; then
  [ -n "$SERVER" ] && SHAPE_USED="A1.Flex 1 OCPU / 6GB"
fi
if [ -z "${SHAPE_USED:-}" ]; then
  echo "==> A1 unavailable in $AD right now — falling back to E2.1.Micro (1GB each)" >&2
  try_pair "VM.Standard.E2.1.Micro" '{"ocpus":1,"memoryInGBs":1}' || { echo "no capacity at all; re-run later" >&2; exit 1; }
  SHAPE_USED="E2.1.Micro 1 OCPU / 1GB (fallback)"
fi

eval "$(wait_running "$SERVER" | sed 's/^\(.*\)|\(.*\)$/S_STATE=\1 S_IP=\2/')"
eval "$(wait_running "$AGENT"  | sed 's/^\(.*\)|\(.*\)$/A_STATE=\1 A_IP=\2/')"

cat <<NEXT
OK shape=$SHAPE_USED
server: $S_STATE $S_IP
agent:  $A_STATE $A_IP

# 1) k3s server
ssh -i ~/.ssh/id_ed25519 ubuntu@$S_IP 'curl -sfL https://get.k3s.io | sh - && sudo cat /var/lib/rancher/k3s/server/node-token'

# 2) agent (paste token)
ssh -i ~/.ssh/id_ed25519 ubuntu@$A_IP "curl -sfL https://get.k3s.io | K3S_URL=https://$S_IP:6443 K3S_TOKEN=<TOKEN> sh -"

# 3) kubeconfig on your Mac
ssh -i ~/.ssh/id_ed25519 ubuntu@$S_IP 'sudo cat /etc/rancher/k3s/k3s.yaml' > ~/.kube/oci-k3s
sed -i '' "s/127.0.0.1/$S_IP/" ~/.kube/oci-k3s
KUBECONFIG=~/.kube/oci-k3s kubectl get nodes
NEXT
