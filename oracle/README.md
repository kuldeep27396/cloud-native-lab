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
# create the 2-VM cluster (asks for your compartment/subnet OCIDs once)
COMPARTMENT_OCID=ocid1.compartment... SUBNET_OCID=ocid1.subnet... \
SSH_KEY=~/.ssh/id_ed25519.pub scripts/oracle-create-lab-vms.sh

ssh ubuntu@<SERVER_IP>   # day-2: install k3s server
ssh ubuntu@<AGENT_IP>    # join agent (script prints the join command)
```

## MCP — manage OCI from this client

`~/.config/opencode/opencode.json` has an `oci` MCP server entry (currently
`"disabled": true`). After `oci setup config` succeeds:

1. Edit `~/.config/opencode/opencode.json` → find `"oci"` → set `"disabled": false`.
2. Restart opencode. You'll get tools like `oracle-oci-cloud list_compute_instances`.
3. That's the official Oracle MCP server, running through your local CLI profile —
   no credentials in chat. ([github.com/oracle/mcp](https://github.com/oracle/mcp))

For Autonomous Databases you'd use the separate **SQLcl MCP** (`sql -mcp`); we don't
need it for this course.
