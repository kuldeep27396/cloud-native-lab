# Cloud networking, explained through what we actually built

Everything in this file maps 1:1 to the resources `oracle/setup-network.sh` created
in your tenancy. Read it with the OCI console open (Networking → Virtual Cloud
Networks → lab-vcn). AWS names are in brackets, because interviews are usually
AWS-flavored.

## 0. The problem cloud networking solves

A cloud datacenter is a building full of other people's computers. If every VM
were directly on the internet, you'd have no privacy, no isolation, and no control
over what traffic reaches you. So a cloud account gives you a **private network** —
your own sandbox of IP space that no other customer can use, with you deciding
what goes in and out.

Everything we created is layers of that one idea:

```text
the internet
     │
┌────┼──────────────────────────────────────────────────┐
│  Internet Gateway (IGW)   ← the front door           │
└────┼──────────────────────────────────────────────────┘
     │  default route: "everything else goes to the IGW"
┌────┼──────────────────────────────────────────────────┐
│  lab-vcn 10.0.0.0/16        ← your private network   │
│  ┌────────────────────────────────────────────────┐  │
│  │ lab-public subnet 10.0.1.0/24 ← your room      │  │
│  │  security list = door rules (which ports open) │  │
│  │   lab-k3s-server  10.0.1.x   lab-k3s-agent     │  │
│  └────────────────────────────────────────────────┘  │
└───────────────────────────────────────────────────────┘
```

## 1. VCN — the private network (why it's needed)

**Virtual Cloud Network** [AWS: VPC]. A software-defined network, `10.0.0.0/16`,
carved out of OCI's infrastructure and reserved for *your* tenancy only.

- `10.0.0.0/16` = the CIDR block: 16 network bits fixed, 16 host bits free →
  65,536 addresses only you can use.
- **Why needed:** isolation (your VMs and other tenants' VMs can't see each other),
  address control (you pick the ranges; they never collide with anything), and a
  policy boundary (all traffic rules attach here or to its subnets).
- **Why we made one:** the k3s VMs need to talk to each other on a private network
  — exactly like a company's servers talk on an internal network, unreachable
  from the street.
- Two VMs inside the same VCN talk **directly over the private network**. Their
  packets never touch the internet. This is why k3s traffic between server and
  agent is "free of the public internet" — and why, for the agent join command,
  you should use the server's *private* IP (`10.0.1.x`), not its public one.

Interview one-liner: *"A VCN is my private, isolated IP space in the cloud — the
network equivalent of getting my own floor in a shared building."*

## 2. Subnet — `lab-public 10.0.1.0/24`

A slice of the VCN: 256 addresses (`10.0.1.0` – `10.0.1.255`). Subnets exist so
you can apply **different rules to different groups** of machines: typically a
public subnet (things that must accept internet traffic) and a private subnet
(databases etc., internet unreachable).

- We named ours `lab-public` because our VMs need public IPs (you `ssh` from home).
- Real companies put app servers in public-ish subnets and databases in private
  ones with **no internet route at all** — the database physically cannot be
  reached from outside, no matter how sloppy the firewall rules are.
- [AWS: subnet; the "public" property in AWS comes from the route table pointing
  at an IGW — same idea, different plumbing.]

## 3. Internet Gateway (IGW)

**The front door between your VCN and the internet.** A managed, redundant box
OCI operates; you attach it to your VCN and reference it from route tables.

- **Why needed:** without an IGW, resources in the VCN have no path to or from the
  internet at all — even VMs with public IPs are unreachable and can't download
  packages. The public IP on a VM is meaningless until a route sends traffic to
  the IGW.
- **What it does NOT do:** filtering. The IGW is a dumb door. Deciding *who* may
  pass is the security list's job; deciding *where* traffic goes is the route
  table's job.
- [AWS: Internet Gateway, attached to the VPC.]

## 4. Route table & the default route

Every packet leaving a VM asks a question: *"which way do I go for this
destination?"* The **route table** [AWS: route table] answers it with longest-prefix-match
rules.

We set exactly one rule:

| Destination | Target | Meaning |
|---|---|---|
| `0.0.0.0/0` | `lab-igw` | "any address not matched otherwise → send to the internet gateway" |

- `0.0.0.0/0` = **the default route**: zero bits of the destination are fixed, so
  it matches *everything*. It's the catch-all.
- Traffic between the two lab VMs (`10.0.1.5` → `10.0.1.6`) matches no route —
  it doesn't need one — both sides are in the same subnet, so packets are
  delivered locally and never see the IGW.
- A packet to `8.8.8.8` matches `0.0.0.0/0` → IGW → internet.
- This is literally your laptop's routing table too: run `netstat -rn | head`,
  the line `default … ` is the same concept. Interviews love "what is 0.0.0.0/0"
  → *"the IPv4 default route; it matches every destination."*

## 5. Security list & ports — the door rules

The **security list** [AWS: security group, roughly] is a stateful firewall
attached at the subnet level. Rules are (direction, protocol, port, source CIDR):

| Port | Why we opened it |
|---|---|
| 22 | SSH — you administer the VMs |
| TCP 6443 | k3s API server — allow the admin IP `/32` and private node subnet |
| UDP 8472 | Flannel VXLAN between nodes on `10.0.1.0/24` only |

The first bootstrap used a public agent join. That agent also needs its
public `/32` until it switches to the private server IP. New joins use the
private IP. Earlier 80/443 rules do not expose a ClusterIP service.

- **Stateful:** if a VM opens an outbound connection (e.g. `apt update` to port
  443), the *reply* packets are allowed back automatically. You never write
  "allow ephemeral ports back".
- Default posture: **deny everything inbound**, which is why the script had to
  add rules explicitly.
- Port facts worth memorizing: 22 SSH, 80 HTTP, 443 HTTPS, 53 DNS, 6443
  Kubernetes API, 2379/2380 etcd, 10250 kubelet, 5432 Postgres, 6379 Redis.
- [AWS: security groups are attached to instances (stateful, allow-only);
  NACLs are the subnet-level stateless cousin — OCI security lists sit between
  the two.]

## 6. The two VMs — why two, why these shapes

`VM.Standard.A1.Flex` (1 OCPU / 6 GB, ARM) × 2, or `E2.1.Micro` (1 GB) fallback.

- **Why a VM at all:** we need *always-on Linux machines* for the persistent
  cluster — your laptop can't stay on all week. A VM = vCPU + RAM + boot volume +
  network interface, provisioned by one API call.
- **Why two:** one node is a toy; two nodes is a *cluster* — scheduling, node
  failure, and drain drills become real. `lab-k3s-server` runs the control plane
  (API server, SQLite, scheduler); `lab-k3s-agent` is a worker that runs workloads.
- **Why ARM (A1):** best free tier (6 GB vs 1 GB). Same k3s, same manifests —
  Kubernetes abstracts the CPU architecture away. [This is also your first taste
  of multi-arch images: anything you `docker build` for these nodes needs an
  arm64 variant or emulation.]
- Shapes are the cloud's t-shirt sizes: OCPU = cores with hyperthreading counted,
  memory in GB. The lab budget caps A1 at 2 OCPUs and 12 GB in total.

## 7. Port 6443 & the k3s API — the control plane's front door

k3s is a certified, single-binary Kubernetes. Its API server listens on 6443 with
TLS. After install:

- Your Mac: `KUBECONFIG=~/.kube/oci-k3s kubectl get pods` → every kubectl command
  is an HTTPS call to `https://<server>:6443`.
- The agent node joins by calling that same endpoint with a shared token.
- That is *the* mental model of Kubernetes: **kubectl never "logs into" a machine —
  it is an HTTP client of the API server.** Everything you've done locally with
  kind is the same API.

## 8. Full walk-throughs (be able to narrate these)

**`ssh ubuntu@<public-ip>` from your Mac:**
1. DNS already resolved; TCP SYN to `<public-ip>:22`.
2. Packet hits OCI edge → VCN's IGW (because public IP).
3. Security list: is port 22 open from your source IP? (yes).
4. NAT: public IP maps to your VM's private IP `10.0.1.x`.
5. sshd answers; your key `~/.ssh/id_ed25519` proves identity (no password ever).

**Agent joins the cluster:**
1. Agent curls the k3s install script (outbound 443 → default route → IGW).
2. Installs kubelet/containerd + registers with `https://<server>:6443` —
   **use the server's private IP** (`10.0.1.x`): traffic stays inside the VCN,
   no IGW involved.
3. Server issues the node a TLS client cert; it appears in `kubectl get nodes`.
4. Your Mac's kubectl sees 2 nodes — one laptop, one cloud, one API.

## 9. Equivalent names across clouds (interview table)

| Concept | OCI | AWS | GCP | What it really is |
|---|---|---|---|---|
| Private network | VCN | VPC | VPC network | your IP space |
| Zone slice | subnet | subnet | subnet | group with shared rules |
| Front door | Internet Gateway | IGW | Cloud NAT + LB | route to internet |
| Where traffic goes | route table | route table | route | per-packet decision |
| Firewall | security list | security group / NACL | firewall rules | port/CIDR allow rules |
| VM | instance | EC2 | Compute Engine | vCPU+RAM+disk+NIC |

## 10. Money and uptime notes

- All of the above is inside Always Free; the **$1 budget alert** in the console is
  your seatbelt. Run `oracle/cost-guard.sh` to audit instances/shapes any time.
- Idle VMs (<10% CPU, <20% net, <20% mem for 7 days) can be reclaimed → START them
  again with `oci compute instance action --action START`. Everything is rebuilt
  from this repo, so termination is annoying, never fatal.

## 11. Ten questions you should now be able to answer

1. Why do clouds give you a private network instead of public IPs on everything?
2. What does `10.0.0.0/16` mean? How many addresses in a `/24`?
3. What is an Internet Gateway, and what does it *not* do?
4. What is `0.0.0.0/0`, and where did we use it?
5. Why can the two VMs talk without any IGW involvement?
6. What makes a security list "stateful"?
7. Why is 6443 open, and what software listens there?
8. What happens when you run `kubectl get nodes` against the OCI cluster?
9. Public vs private subnet — why would a database live in the latter?
10. Where does your SSH private key live, and why is that important?
