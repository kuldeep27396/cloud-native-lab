#!/usr/bin/env bash
# One-command audit: every compute instance + shape, so anything non-free is visible.
set -euo pipefail
: "${COMPARTMENT_OCID:=$(oci iam compartment list --all --query 'data[?"lifecycle-state"==`ACTIVE`] | [0].id' --raw-output)}"

echo "==> compute instances"
oci compute instance list --compartment-id "$COMPARTMENT_OCID" --all \
  --query 'data[].{name:"display-name",shape:shape,state:"lifecycle-state",ocpus:"shape-config"."ocpus",mem:"shape-config"."memory-in-g-b-s"}' \
  --output table

TOTAL_OCPU=$(oci compute instance list --compartment-id "$COMPARTMENT_OCID" --all \
  --query "data[?shape=='VM.Standard.A1.Flex'] | sum([?\"lifecycle-state\"!='TERMINATED'][].\"shape-config\".ocpus)" --raw-output 2>/dev/null || echo "?")

echo "==> running A1 OCPUs: ${TOTAL_OCPU} (Always Free ceiling: 2)"
[ "$TOTAL_OCPU" != "?" ] && [ "$(echo "$TOTAL_OCPU > 2" | bc -l)" = "1" ] && \
  echo "WARNING: above Always Free ceiling — bills possible" || true
