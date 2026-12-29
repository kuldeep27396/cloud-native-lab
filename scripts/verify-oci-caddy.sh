#!/usr/bin/env bash
# Check the public edge without creating an incident or printing credentials.
set -euo pipefail
AGENT_IP=${AGENT_IP:?set AGENT_IP to the worker IPv4 address}
[[ $AGENT_IP =~ ^[0-9]+(\.[0-9]+){3}$ ]] || exit 1
host="incident-api.${AGENT_IP//./-}.sslip.io"
url="https://$host"
credentials="$HOME/.kube/oci-incident-api.credentials"
expect() {
  local expected=$1 actual
  shift
  actual=$(curl -q -sS --max-time 10 -o /dev/null -w '%{http_code}' "$@")
  if [[ $actual != "$expected" ]]; then
    echo "Expected HTTP $expected, got $actual for ${!#}" >&2
    exit 1
  fi
}

expect 308 "http://$host/docs"
expect 401 "$url/"
expect 401 "$url/docs"
expect 401 -X POST "$url/incidents"
expect 401 -u lab:incorrect "$url/readyz"
expect 302 --netrc-file "$credentials" "$url/"
expect 200 --netrc-file "$credentials" "$url/docs"
curl -q -fsS --max-time 10 --netrc-file "$credentials" "$url/readyz" | jq -e '.status == "ready"'
echo "Verified HTTPS and password protection: $url/docs"
