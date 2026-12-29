# Oracle Cloud (Always Free) — the course's persistent free host

Use this for things a laptop shouldn't carry: a long-running multi-node cluster,
Argo CD / Prometheus that stays alive between weekends, and SSH-based practice.

## The limits we stay inside (Always Free)

| Resource | Limit |
|---|---|
| Ampere A1 Flex (ARM64) | **2 OCPUs + 12 GB RAM total**, as 1–2 VMs |
| Block storage | 200 GB total (each boot volume min 47 GB → fits 2) |
| Outbound traffic | 10 TB/month (huge) |
| Load balancer | 1 flexible LB, 10 Mbps |

Our standard layout: **two VMs × 1 OCPU / 6 GB each** → a real two-node k3s
cluster with real networking. Alternative: one VM × 2 OCPU / 12 GB.

## "It sleeps after some time" — the real story

Oracle doesn't sleep VMs; it **reclaims idle Always Free instances** after 7 days of
being below all three thresholds: CPU <10%, network <20% of baseline, and
(memory <20% only counts for paid shapes). Reclaim = stopped; after 7 more days
stopped it may be terminated.

Mitigation, honestly:
- Keep the k3s cluster + monitoring deployed on the VM. Real workloads routinely
  exceed the CPU threshold on their own. (**Don't** add busy-loop CPU burn cycles —
  that violates the Always Free terms.)
- If reclaimed: one `oci compute instance action --action START` brings it back.
- Your real backup is this repo: rebuild takes minutes because everything is in Git.

## Staying at $0

1. Console: **Governance → Budgets → create a $1 budget with email alert.** Do this first.
2. Never create paid shapes: only `VM.Standard.A1.Flex` and `VM.Standard.E2.1.Micro` count as Always Free.
3. `oracle/cost-guard.sh` prints every instance and shape so you can audit in one command.
4. Watch home-region capacity errors: "out of host capacity" = try another AD later; that's a capacity to wait for, not a cost.

## One-time setup (you do the two interactive parts)

```bash
make oracle-setup        # installs oci-cli + shows auth instructions
oci setup config         # interactive: creates ~/.oci/config + API key pair
                         # Console → Identity → My profile → API keys → Add public key
```

Prefer the API-key flow over `oci session authenticate` — session tokens expire
(~1 hour), the course runs for weeks.

After auth works (`oci iam region list` prints JSON):

```bash
# New lab only. Skip VM creation if the pair already exists.
export COMPARTMENT_OCID=<your-compartment-ocid> ADMIN_CIDR=<your-public-ip>/32
oracle/setup-network.sh
export SUBNET_OCID=<subnet-ocid-from-setup>
SSH_KEY="$HOME/.ssh/id_ed25519.pub" oracle/create-lab-vms.sh

# Verify the two SSH host keys before the non-interactive bootstrap.
ssh ubuntu@<server-ip> hostname
ssh ubuntu@<agent-ip> hostname
SERVER_IP=<server-ip> AGENT_IP=<agent-ip> scripts/oci-k3s-bootstrap.sh
scripts/oci-gitops.sh
```

## Verify the live cluster without changing your kind context

```bash
export KUBECONFIG="$HOME/.kube/oci-k3s"  # in a dedicated shell
kubectl get nodes -o wide
kubectl -n argocd get application incident-platform-prod \
  -o jsonpath='{.status.sync.status} {.status.health.status} {.status.operationState.phase} {.status.sync.revision}{"\n"}'
kubectl -n app get pods,job,pvc
kubectl get --raw /api/v1/namespaces/app/services/api:80/proxy/readyz
kubectl get --raw /api/v1/namespaces/app/services/api:80/proxy/version
kubectl -n app port-forward svc/api 18080:80
```

Open `http://127.0.0.1:18080/docs` while the last command runs. This connects
directly to the ClusterIP service and bypasses the optional public proxy.
If your public IP changes, add the new `/32` for TCP 6443 to `lab-vcn`'s
security list and retire your old rule. Keep SSH access while testing.

## Optional password-protected HTTPS

After GitOps reports `Healthy`, run these commands from the repo root on your Mac:

```bash
export AGENT_IP=<worker-public-ipv4>
scripts/oci-caddy.sh
# Allow time for Let's Encrypt to issue the first certificate.
scripts/verify-oci-caddy.sh
url="https://incident-api.${AGENT_IP//./-}.sslip.io"
curl --netrc-file ~/.kube/oci-incident-api.credentials "$url/version"
```

Open `$url/docs` in a browser. The username is `lab`. To copy the password on
macOS, run `awk '{printf "%s", $6}' ~/.kube/oci-incident-api.credentials | pbcopy`.
Keep this file private (mode `600`). Anyone with the password can write incidents.
Always sign in over HTTPS.

The free sslip.io hostname resolves to the worker's public IP. Caddy runs as a
systemd service on that VM, redirects HTTP to HTTPS, renews the certificate and
checks the password before forwarding to `app/api`. It stores a bcrypt hash and
strips the Authorization header. The API itself still trusts internal traffic.
The worker needs inbound TCP 80 and 443 in both the OCI security list and Ubuntu
firewall. This uses the existing VM and requires no paid domain or API Gateway.

Ordinary rollouts keep the Service address. If the Service gets a new ClusterIP,
rerun `scripts/oci-caddy.sh` to refresh the proxy. It reuses the local login.
If the public IP changes, retire the old login file, update `AGENT_IP` and rerun
the setup to create a new hostname and password. Stop using the old URL.
To take the public endpoint offline, run
`ssh ubuntu@"$AGENT_IP" 'sudo systemctl disable --now caddy'`.

## What the bootstrap does on the two E2 Micro VMs

1. `oci-node.sh` adds 2 GiB swap on the existing boot disk, persists it in
   `fstab`, and sets a 450 MiB Go memory target for the server. This is a soft
   target. With only 1 GiB per node, API requests can time out during image pulls.
2. The OCI security list and Ubuntu's `INPUT` chain both need to accept 6443.
   The script inserts rules before Ubuntu's final `REJECT`. UDP 8472 carries
   Flannel traffic between private IPs. `FORWARD` lets packets move between
   pod interfaces. A node can register successfully while pod DNS still fails.
3. `oci-k3s-bootstrap.sh` skips Traefik, ServiceLB and metrics-server. It adds
   the public server IP to the TLS certificate, validates the new kubeconfig
   before replacing the old one and sends the join token over SSH stdin.
   It waits for both nodes. Never uninstall the server to clear a stale client CA.
4. `oci-gitops.sh` installs pinned Argo CD Core, omits ApplicationSets and
   places the repo server on the worker. It creates `app/postgres-secret` once,
   before applying the AppProject and Application. Preserve that secret with
   the database: a new random password will not unlock an existing volume.
5. `oci-micro` inherits `prod`'s image tag. One API pod and PostgreSQL share
   the worker. There is no HPA, PDB or failover; losing the worker disk loses
   the lab data. Keep monitoring, Istio and inference exercises on kind.

## MCP — manage OCI from this client

`~/.config/opencode/opencode.json` has an `oci` MCP server entry (currently
`"disabled": true`). After `oci setup config` succeeds:

1. Edit `~/.config/opencode/opencode.json` → find `"oci"` → set `"disabled": false`.
2. Restart opencode. You'll get tools like `oracle-oci-cloud list_compute_instances`.
3. That's the official Oracle MCP server, running through your local CLI profile —
   no credentials in chat. ([github.com/oracle/mcp](https://github.com/oracle/mcp))

For Autonomous Databases you'd use the separate **SQLcl MCP** (`sql -mcp`); we don't
need it for this course.
