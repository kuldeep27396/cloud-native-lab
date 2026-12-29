#!/usr/bin/env bash
# Creates (idempotently) lab-vcn: internet gateway, default route, public subnet,
# and permits k3s API and private Flannel traffic. Prints the lab subnet ID.
set -euo pipefail
export SUPPRESS_LABEL_WARNING=True
: "${ADMIN_CIDR:?set ADMIN_CIDR to your public IPv4 address/32}"
[[ $ADMIN_CIDR =~ ^[0-9.]+/32$ ]] || { echo "Expected one IPv4 /32" >&2; exit 1; }
: "${COMPARTMENT_OCID:?export COMPARTMENT_OCID=$(grep '^tenancy=' ~/.oci/config | cut -d= -f2)}"

vcn_id() {
  oci network vcn list --compartment-id "$COMPARTMENT_OCID" \
    --display-name lab-vcn --query 'data[0].id' --raw-output 2>/dev/null || true
}
VCN_ID="$(vcn_id)"
if [ -z "${VCN_ID:-}" ]; then
  echo "==> creating lab-vcn" >&2
  VCN_ID=$(oci network vcn create --compartment-id "$COMPARTMENT_OCID" \
    --display-name lab-vcn --dns-label labvcn --cidr-blocks '["10.0.0.0/16"]' \
    --wait-for-state AVAILABLE --query 'data.id' --raw-output)
fi

IGW_ID=$(oci network internet-gateway list --compartment-id "$COMPARTMENT_OCID" \
  --vcn-id "$VCN_ID" --query 'data[0].id' --raw-output 2>/dev/null || true)
[ -z "${IGW_ID:-}" ] && IGW_ID=$(oci network internet-gateway create \
  --compartment-id "$COMPARTMENT_OCID" --vcn-id "$VCN_ID" --is-enabled true \
  --display-name lab-igw --query 'data.id' --raw-output) && echo "==> igw created" >&2

RT_ID=$(oci network route-table list --compartment-id "$COMPARTMENT_OCID" \
  --vcn-id "$VCN_ID" --query 'data[0].id' --raw-output)
oci network route-table update --rt-id "$RT_ID" \
  --route-rules "[{\"destination\":\"0.0.0.0/0\",\"networkEntityId\":\"$IGW_ID\"}]" --force >/dev/null \
  && echo "==> default route -> internet gateway" >&2

SUBNET_ID=$(oci network subnet list --compartment-id "$COMPARTMENT_OCID" \
  --vcn-id "$VCN_ID" --display-name lab-public --query 'data[0].id' --raw-output 2>/dev/null || true)
if [ -z "${SUBNET_ID:-}" ]; then
  SUBNET_ID=$(oci network subnet create --compartment-id "$COMPARTMENT_OCID" \
    --vcn-id "$VCN_ID" --display-name lab-public --cidr-block 10.0.1.0/24 \
    --query 'data.id' --raw-output)
  echo "==> subnet created" >&2
fi

# Leave existing rules intact. VXLAN must only be reachable on the private subnet.
SL_ID=$(oci network security-list list --compartment-id "$COMPARTMENT_OCID" \
  --vcn-id "$VCN_ID" --query 'data[0].id' --raw-output)
SL=$(oci network security-list get --security-list-id "$SL_ID" --output json)
RULES=$(jq -ce --arg admin "$ADMIN_CIDR" '
  .data."ingress-security-rules" |
  reduce [["6",$admin,6443],["6","10.0.1.0/24",6443],["17","10.0.1.0/24",8472]][] as [$proto,$src,$port]
  (.;
    if any(.[]; .protocol == $proto and .source == $src and
       ((."tcp-options" // ."udp-options")."destination-port-range" | .min == $port and .max == $port))
    then .
    else . + [{protocol:$proto, source:$src,
      (if $proto=="6" then "tcpOptions" else "udpOptions" end):{destinationPortRange:{min:$port,max:$port}}}]
    end)
' <<< "$SL")
oci network security-list update --security-list-id "$SL_ID" \
  --if-match "$(jq -r .etag <<< "$SL")" --ingress-security-rules "$RULES" --force >/dev/null

echo "COMPARTMENT_OCID=$COMPARTMENT_OCID"
echo "SUBNET_OCID=$SUBNET_ID"
