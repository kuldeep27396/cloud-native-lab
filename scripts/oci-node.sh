#!/usr/bin/env bash
# Run as root on the lab's Ubuntu VMs. Preserve OCI's SSH and metadata rules.
set -euo pipefail
role=${1:?server or agent}
[[ $role == server || $role == agent ]]

if (( $(awk '/MemTotal/ {print $2}' /proc/meminfo) < 2000000 )); then
  if [[ ! -e /swapfile ]]; then
    umask 077
    fallocate -l 2G /swapfile
    mkswap /swapfile
  fi
  grep -q '^/swapfile ' /proc/swaps || swapon /swapfile
  grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
  if [[ $role == server ]]; then
    echo 'vm.swappiness=10' > /etc/sysctl.d/90-oci-micro.conf
    sysctl -p /etc/sysctl.d/90-oci-micro.conf
    mkdir -p /etc/systemd/system/k3s.service.d
    printf '%s\n' '[Service]' 'Environment=GOMEMLIMIT=450MiB' > /etc/systemd/system/k3s.service.d/oci-micro.conf
    systemctl daemon-reload
  fi
fi

# Insert just before Ubuntu's REJECT, after any Kubernetes policy chains.
# Persist only our own rules; iptables-save would also freeze live pod IPs.
allow() {
  local chain=$1 pos rule
  shift
  if ! iptables -w -C "$chain" "$@" -j ACCEPT 2>/dev/null; then
    pos=$(iptables -w -L "$chain" -n --line-numbers | awk '$2=="REJECT" {print $1; exit}')
    iptables -w -I "$chain" "${pos:?missing OCI REJECT}" "$@" -j ACCEPT
  fi
  rule="-A $chain $* -j ACCEPT"
  grep -Fxq -- "$rule" /etc/iptables/rules.v4 ||
    sed -i "/^-A $chain -j REJECT/i $rule" /etc/iptables/rules.v4
}
allow INPUT -s 10.0.1.0/24 -p udp --dport 8472
allow FORWARD -i cni0 -s 10.42.0.0/16
allow FORWARD -i flannel.1 -s 10.42.0.0/16
allow FORWARD -o cni0 -d 10.42.0.0/16 -m conntrack --ctstate RELATED,ESTABLISHED
if [[ $role == server ]]; then
  allow INPUT -p tcp -m tcp --dport 6443
elif [[ ${2:-} == caddy ]]; then
  systemctl is-active --quiet caddy
  allow INPUT -p tcp --dport 80
  allow INPUT -p tcp --dport 443
fi
iptables-restore --test < /etc/iptables/rules.v4
