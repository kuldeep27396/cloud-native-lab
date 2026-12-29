#!/usr/bin/env bash
# Installs the OCI CLI and prints the remaining (interactive) steps.
set -euo pipefail
command -v oci >/dev/null || brew install oci-cli

echo "==> oci-cli installed: $(oci --version)"
echo
echo "Remaining manual steps:"
echo "  1) oci setup config"
echo "     - pick your home region when asked"
echo "     - say yes to writing a key pair (~/.oci/oci_api_key.pem)"
echo "  2) Console → Identity → My profile → API keys → Add API key → paste the public key"
echo "  3) verify: oci iam region list --query 'data[].name' --output table"
echo
echo "Stay-free guardrail (do once): Console → Governance → Budgets → \$1 budget + email alert"
