#!/usr/bin/env bash
# Publish the lab API from the Ubuntu worker, after scripts/oci-gitops.sh.
set -euo pipefail
cd "$(dirname "$0")"
AGENT_IP=${AGENT_IP:?set AGENT_IP to the worker IPv4 address}
[[ $AGENT_IP =~ ^[0-9]+(\.[0-9]+){3}$ ]] || exit 1
host="incident-api.${AGENT_IP//./-}.sslip.io"
agent() { ssh -o BatchMode=yes -i "${KEY:-$HOME/.ssh/id_ed25519}" "ubuntu@$AGENT_IP" "$@"; }
ip=$(kubectl --kubeconfig "$HOME/.kube/oci-k3s" -n app get svc api -o jsonpath='{.spec.clusterIP}')
[[ $ip =~ ^10\.43\.[0-9]+\.[0-9]+$ ]] || exit 1
agent "test \"\$(hostname)\" = lab-k3s-agent && curl -fsS --max-time 10 http://$ip/readyz" |
  jq -e '.status == "ready"'

agent 'sudo bash -s' <<'INSTALL'
set -euo pipefail
if ! command -v caddy >/dev/null; then
  repo=https://dl.cloudsmith.io/public/caddy/stable
  key=/usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -fsSL "$repo/gpg.key" | gpg --batch --yes --dearmor -o "$key"
  chmod 644 "$key"
  echo "deb [signed-by=$key] $repo/deb/debian any-version main" > /etc/apt/sources.list.d/caddy-stable.list
  apt-get -qq update
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends caddy
elif ! grep -qx '# Managed by oci-caddy.sh' /etc/caddy/Caddyfile; then
  echo 'Refusing to replace an unmanaged Caddyfile' >&2
  exit 1
fi
INSTALL

umask 077
credentials="$HOME/.kube/oci-incident-api.credentials"
if [[ ! -e $credentials ]]; then
  password=$(openssl rand -hex 24)
  (set -C; printf 'machine %s login lab password %s\n' "$host" "$password" > "$credentials")
fi
chmod 600 "$credentials"
read -r machine name login user label password < "$credentials"
if [[ "$machine $name $login $user $label" != "machine $host login lab password" || ! $password =~ ^[a-f0-9]{48}$ ]]; then
  echo "Check the hostname and credentials in $credentials before continuing" >&2
  exit 1
fi
hash=$(printf '%s' "$password" | agent 'caddy hash-password --algorithm bcrypt')
unset password

agent 'set -eu
  config=$(sudo mktemp /etc/caddy/Caddyfile.XXXXXX)
  trap "sudo rm -f $config" EXIT
  sudo tee "$config" >/dev/null
  sudo caddy validate --adapter caddyfile --config "$config"
  sudo chown root:caddy "$config"
  sudo chmod 640 "$config"
  sudo mv "$config" /etc/caddy/Caddyfile
  sudo systemctl enable caddy
  sudo systemctl reload-or-restart caddy' <<EOF
# Managed by oci-caddy.sh
$host {
	route {
		basic_auth {
			lab $hash
		}
		redir / /docs 302
		reverse_proxy $ip:80 {
			header_up -Authorization
		}
	}
}
EOF
agent 'sudo bash -s -- agent caddy' < oci-node.sh
echo "Caddy will obtain a certificate for https://$host/docs. Credentials: $credentials"
