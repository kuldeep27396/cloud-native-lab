#!/usr/bin/env bash
# Creates (idempotently) lab-vcn: internet gateway, default route, public subnet,
# and opens 22/6443/80/443. Prints the SUBNET_OCID that create-lab-vms.sh needs.
set -euo pipefail
export SUPPRESS_LABEL_WARNING=True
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

# Default security list: open 6443 (k3s API), 80, 443. SSH 22 usually pre-exists.
SL_ID=$(oci network security-list list --compartment-id "$COMPARTMENT_OCID" \
  --vcn-id "$VCN_ID" --query 'data[0].id' --raw-output)
RULES=$(oci network security-list get --security-list-id "$SL_ID" \
  --query 'data."ingress-security-rules"' --output json)
EXTRA='
 {"protocol":"6","source":"0.0.0.0/0","tcpOptions":{"destinationPortRange":{"min":6443,"max":6443}}},
 {"protocol":"6","source":"0.0.0.0/0","tcpOptions":{"destinationPortRange":{"min":80,"max":80}}},
 {"protocol":"6","source":"0.0.0.0/0","tcpOptions":{"destinationPortRange":{"min":443,"max":443}}}'
echo "$RULES" | jq -c ". + [$EXTRA]" > /tmp/lab-sl-rules.json
oci network security-list update --security-list-id "$SL_ID" \
  --ingress-security-rules "file:///tmp/lab-sl-rules.json" --force >/dev/null \
  && echo "==> ingress 22/80/443/6443 open" >&2

echo "COMPARTMENT_OCID=$COMPARTMENT_OCID"
echo "SUBNET_OCID=$SUBNET_ID"
