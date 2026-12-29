# Interview questions — cloud-native / platform engineering

160 questions with model answers. Bold = the question as an interviewer asks it.
Follow the lab paths under each answer. Continue with
[Q161–170: policy and secrets](questions-policy-secrets.md).

## Linux & Docker (Q1–Q15)

**Q1: What actually happens when a container starts?**
The runtime (containerd/dockerd) takes the image's layered rootfs, adds a thin writable layer on top, creates isolated namespaces (pid, net, mount, uts, ipc, user), applies cgroup limits for CPU/memory, then executes the image's ENTRYPOINT/CMD as PID 1 in that namespace tree. A container is a process with isolation and limits, not a lightweight VM.
Follow-ups: What is the difference between a process in a container and a VM? (Hint: shared kernel.)
Where it lives in the course: labs/01-docker

**Q2: Image vs container — what's the difference?**
An image is an immutable, versioned pile of filesystem layers plus metadata (entrypoint, env, exposed ports). A container is a running instance of that image: the read-only layers plus a writable top layer and a live process. One image can spawn many containers.
Follow-ups: Why do images make rollbacks easy?
Where it lives in the course: labs/01-docker

**Q3: Why do we use multi-stage Docker builds?**
To keep build tools (compilers, package managers, dev dependencies) out of the final image. The compile/install stage produces artifacts; the final stage copies only what the runtime needs. Smaller images mean faster pulls, smaller attack surface, and fewer CVEs to triage. In this repo `make docker-build` builds `docker/Dockerfile.basic` next to the multi-stage `docker/Dockerfile` and prints the size difference.
Follow-ups: A colleague's image is 1.4 GB. How would you shrink it?
Where it lives in the course: labs/01-docker

**Q4: Explain Docker layer caching and how you exploit it.**
Each instruction creates a layer keyed by its inputs; if nothing the instruction depends on changed, the cached layer is reused. So you order the Dockerfile from least- to most-frequently-changing: base image, system packages, dependency manifests (requirements.txt/pyproject), install, then application code. Copying code before installing deps invalidates the expensive install layer on every commit.
Follow-ups: What breaks caching when you use `COPY . /app` first?
Where it lives in the course: labs/01-docker

**Q5: What is the union filesystem and why does it matter?**
OverlayFS stacks read-only image layers under a per-container writable layer; reads fall through to the lower layers, writes copy-up to the top layer. Consequences: images share layers on disk, containers start instantly, but heavy write workloads to the container rootfs are slower than a volume and bloat the writable layer.
Follow-ups: Where should a database inside a container write its data?
Where it lives in the course: labs/01-docker

**Q6: What breaks first in a container that runs out of memory?**
The kernel OOM killer terminates processes based on oom_score within the container's cgroup limit. In Kubernetes that shows up as `OOMKilled` with restart count climbing. CPU over the limit behaves differently: the process is throttled by the CFS scheduler, not killed — that distinction matters when reading `kubectl describe pod`.
Follow-ups: How do you tell CPU throttling apart from an OOM kill?
Where it lives in the course: labs/01-docker (+ failures/ drill `oom`)

**Q7: CMD vs ENTRYPOINT?**
ENTRYPOINT defines the executable the container always runs; CMD supplies default arguments to it (or a default command when there is no ENTRYPOINT). Kubernetes `command` overrides ENTRYPOINT and `args` overrides CMD. Pattern: ENTRYPOINT for the binary, CMD for flags so `docker run image --flag` works.
Follow-ups: This repo's db-init compose service uses only `command: ["python","-m","app.db_init"]` — what runs and why does it work?
Where it lives in the course: labs/01-docker

**Q8: How do containers on the same network reach each other in Docker Compose?**
Compose creates a user-defined bridge network with embedded DNS, so containers resolve each other by service name. In `docker/compose.yaml` the API connects to `postgresql+psycopg://postgres:lab@db:5432/incidents` — `db` is the service name, not an IP, which is the whole point of the embedded DNS.
Follow-ups: Why should you never hardcode container IPs?
Where it lives in the course: labs/01-docker

**Q9: How do you healthcheck containers in Compose so dependencies start in the right order?**
Give the dependency a `healthcheck` (here `pg_isready -U postgres` on postgres) and set `depends_on: { db: { condition: service_healthy } }` on the consumer. The default `depends_on` only waits for process start, which races real readiness — a classic cause of crash-on-start APIs.
Follow-ups: What's the Kubernetes equivalent of `service_healthy`?
Where it lives in the course: labs/01-docker

**Q10: Why should containers run as non-root, and how do you enforce it?**
If a container process escapes, root-in-container is much closer to root-on-host. Enforce in the image (`USER` directive) and at runtime (`securityContext.runAsNonRoot: true` — the repo's Deployment sets it plus `drop: [ALL]` capabilities and `allowPrivilegeEscalation: false`). Kubernetes will refuse to start a pod whose image runs as UID 0 when runAsNonRoot is set.
Follow-ups: What does `allowPrivilegeEscalation: false` actually stop?
Where it lives in the course: labs/01-docker

**Q11: What's the difference between build-time ARG and runtime ENV?**
ARG exists only during `docker build`, can't be read by the running process, and is baked into cache keys — never put secrets in it, because they land in image history. ENV is set in the image metadata and visible to the process at runtime; runtime secrets belong in the orchestrator's secret mechanism, not the image.
Follow-ups: How would you check whether a secret leaked into image layers?
Where it lives in the course: labs/01-docker

**Q12: How would you debug a container that exits immediately?**
Get the exit code (`docker compose ps` shows it / `kubectl describe pod` shows Last State) and the logs (`docker logs` / `kubectl logs --previous`). If there are no logs, the entrypoint is likely wrong — override it with an interactive shell (`docker run --entrypoint sh -it image`) and run the entrypoint manually. Exit code 137 = SIGKILL (usually OOM or orchestrator kill); 1 = application error.
Follow-ups: Exit code 0 but container keeps restarting — what is it?
Where it lives in the course: labs/01-docker

**Q13: Distroless or slim base images — tradeoffs?**
Smaller surface area, fewer packages, fewer CVEs, faster pulls. Cost: no shell, so debugging needs ephemeral debug containers or a separate debug image. A pragmatic middle ground used everywhere is `python:3.x-slim` — small enough, still debuggable.
Follow-ups: In production you can't `kubectl exec` a shell into a distroless pod — what do you use instead?
Where it lives in the course: labs/01-docker

**Q14: Why is writing logs to stdout/stderr the right pattern in containers?**
The runtime captures the process's fd 1/2 and stores it; `docker logs` and `kubectl logs` then work without any agent. Writing to files inside the container hides logs from the platform, loses them on restart, and bloats the writable layer. Structured one-line JSON logs also parse cleanly into every log pipeline.
Follow-ups: How would you ship logs to a central system?
Where it lives in the course: labs/01-docker

**Q15: What is the Docker socket and why is mounting it a risk?**
`/var/run/docker.sock` is the Docker daemon's control API; a container that mounts it can create privileged containers and effectively own the host. This is exactly why CI runners and in-cluster builders need scrutiny, and why rootless/BuildKit-based builders or Kaniko are preferred in shared pipelines.
Follow-ups: Where in the supply chain do image signatures (cosign) fit?
Where it lives in the course: labs/01-docker

## Kubernetes architecture (Q16–Q35)

**Q16: Name the control plane components and what each does.**
kube-apiserver is the front door — every read/write goes through it (authn/authz, admission, validation). etcd stores all cluster state as a strongly consistent key-value store. kube-scheduler picks a node for unscheduled pods. kube-controller-manager runs the loops (Deployment, ReplicaSet, Job, Node...) that drive current state toward desired state. In cloud setups a cloud-controller-manager manages nodes/routes/LBs.
Follow-ups: Which of these does kind run as static pods?
Where it lives in the course: labs/02-kubernetes-core

**Q17: What does the kubelet actually do?**
It's the node agent: it receives the list of pods assigned to its node (from the API server or static manifests), tells the container runtime to run them, mounts volumes, executes probes, enforces eviction thresholds, and reports node/pod status back to the API server. If the kubelet stalls, the node goes NotReady even though the pods may still be running.
Follow-ups: What happens to end users when a node is NotReady?
Where it lives in the course: labs/02-kubernetes-core

**Q18: What happens when etcd is down?**
Nothing new can be scheduled or changed — the API server can't read/write state, so `kubectl` mutations fail and controllers go blind. Existing pods keep running because kubelets continue reconciling their local assignment. That's why etcd needs an odd-sized quorum (3 or 5) with 2f+1 fault tolerance.
Follow-ups: Why is HA etcd always 3 or 5 members, never 4?
Where it lives in the course: labs/02-kubernetes-core

**Q19: Explain the reconciliation loop.**
Every Kubernetes controller is a loop: watch the desired state (spec) and the observed state (status) via the API, compute the diff, act to close the gap, repeat. It's level-triggered, not edge-triggered — a missed event is fixed on the next pass. This is the one mental model that explains Deployments, HPA, Argo CD, and Istio config distribution: they're all the same loop at different layers.
Follow-ups: Why is level-triggered more robust than an event queue?
Where it lives in the course: labs/02-kubernetes-core

**Q20: You change a Deployment's image. Trace what happens end to end.**
API server validates and stores the new spec → Deployment controller creates a new ReplicaSet → ReplicaSet controller creates pods → scheduler binds them to nodes → kubelets pull the image and start containers → pods pass readiness → endpoints are updated → Service routes to new pods → old ReplicaSet scales down within maxSurge/maxUnavailable → probe failures or ImagePullBackOff leave the rollout stuck, which `kubectl rollout status` and `describe` show.
Follow-ups: The rollout is stuck at 1 new pending pod. Where do you look first?
Where it lives in the course: labs/02-kubernetes-core

**Q21: kubectl apply — what happens under the hood?**
The manifest is sent to the API server, authenticated, authorized by RBAC, run through admission controllers (mutating then validating), validated against the schema, and stored in etcd. `apply` additionally computes a three-way merge between your manifest, the last-applied-configuration annotation, and live state — that's what distinguishes it from `create`, which is imperative and replaces.
Follow-ups: Why does mixing `kubectl edit` with `apply` cause confusion?
Where it lives in the course: labs/02-kubernetes-core

**Q22: What does kube-proxy do and in which modes?**
It programs the network rules that make Services work: it watches Services/EndpointSlices and installs iptables or IPVS rules on each node so traffic to a Service IP is DNAT'd to a healthy pod. In the Gateway/API-gateway world kube-proxy is still in the path for ordinary in-cluster Services — Istio's ingress gateway terminates at a Service like anything else.
Follow-ups: Why doesn't kind break when you have 500 Services? (Hint: userspace mode doesn't scale.)
Where it lives in the course: labs/02-kubernetes-core

**Q23: Are namespaces a security boundary?**
No — they primarily organize API objects, RBAC scopes, quotas, and default policies. Namespaces become *part of* a security boundary when combined with NetworkPolicy, RBAC, quotas, and admission policy (which is how Argo CD's AuthorizationPolicy and this repo's network policies scope by namespace). Treat them as a label, not a wall.
Follow-ups: What four mechanisms do you add to turn a namespace into a tenant?
Where it lives in the course: labs/02-kubernetes-core

**Q24: How does the scheduler decide where a pod goes?**
Filter then score. Filter drops nodes that can't run the pod: insufficient resources, unaffinitive nodeSelector/taints, conflicting pod anti-affinity, volume constraints. Score ranks the survivors (spreading, bin-packing, affinity weights); the top node gets the binding. Higher PriorityClass pods can preempt lower ones.
Follow-ups: What pods does the scheduler *not* schedule?
Where it lives in the course: labs/02-kubernetes-core

**Q25: What are events and why do you read them first?**
Events are records controllers and kubelet write when something notable happens: PodScheduled, Pulling, Pulled, BackOff, Unhealthy probe, FailedScheduling, OOMKilling. `kubectl describe pod` and `kubectl get events --sort-by=.lastTimestamp` almost always name the failure class in one command — this is step 2 of the repo's failure-drill protocol.
Follow-ups: Why shouldn't you alert on events directly?
Where it lives in the course: labs/02-kubernetes-core (+ failures/)

**Q26: What are static pods?**
Pods whose manifest lives on the node's filesystem (`/etc/kubernetes/manifests`) and that the kubelet runs directly, without the scheduler. Control plane components in kubeadm and kind clusters run this way — which is why they show up as pods mirrored in the API but survive API server loss.
Follow-ups: How do you recognize a static pod in `kubectl get pods -n kube-system`?
Where it lives in the course: labs/02-kubernetes-core

**Q27: Why would a node go NotReady?**
The kubelet stopped reporting: kubelet crash or cert expiry, node network partition, disk/memory pressure (eviction), CNI broken, or the node froze. Triage: can't SSH → `kubectl describe node` shows last heartbeat and conditions; can SSH → `journalctl -u kubelet`, disk pressure, `crictl ps`. In a kind cluster it's usually resource exhaustion of the Docker VM (colima has 4 CPU / 6 GB in this course).
Follow-ups: What happens to StatefulSet pods on a NotReady node?
Where it lives in the course: labs/02-kubernetes-core

**Q28: What are QoS classes and why do they matter during node pressure?**
Guaranteed (requests == limits for all containers), Burstable (some requests set), BestEffort (nothing set). Under memory pressure the kubelet evicts BestEffort first, then Burstable, then Guaranteed. Requests are a scheduling promise; limits are an enforcement ceiling; QoS is the eviction order derived from how you set them.
Follow-ups: Why does the repo set requests but only a memory limit on the API?
Where it lives in the course: labs/02-kubernetes-core

**Q29: Requests vs limits — what does each one really do?**
Requests feed the scheduler ("this pod needs 100m CPU to deserve a node") and set the CPU share floor. Limits enforce ceilings: memory over limit → cgroup OOM kill; CPU over limit → throttle, never kill. Omitted CPU limits avoid silent throttling; omitted requests make the scheduler blind and the pod BestEffort-ish.
Follow-ups: Why do many SRE teams set memory limits but not CPU limits?
Where it lives in the course: labs/02-kubernetes-core

**Q30: What is kind and why does this course use it?**
kind (Kubernetes IN Docker) runs Kubernetes nodes as containers, giving a real API server, scheduler, and kubelets on a laptop. This repo's `cluster/kind-multi.yaml` creates a control plane plus two workers labeled `zone: z1`/`zone: z2` (used for topology-spread labs), and maps NodePort 30080 to host port 80 so the Istio gateway is reachable at `http://localhost`.
Follow-ups: What breaks if you try to hostPort-map 80 without root/privileges on some setups?
Where it lives in the course: labs/02-kubernetes-core

**Q31: What happens when a pod is deleted?**
SIGTERM to the container, the preStop hook runs if defined, the endpoint is removed concurrently, then SIGKILL after `terminationGracePeriodSeconds`. Because endpoint removal and SIGTERM race, always set a preStop sleep (or drain in-app) for in-flight requests on a service terminated from a Service — otherwise a tiny fraction of requests hit a dying pod.
Follow-ups: How long should terminationGracePeriodSeconds be for a web API?
Where it lives in the course: labs/02-kubernetes-core

**Q32: Explain the controller chain for a Deployment.**
Deployment → ReplicaSet(s) → Pods. The Deployment never touches pods directly; it owns ReplicaSets and scales them up/down during rollouts. Diagnosing "why isn't my pod running" means walking down the chain: `kubectl get deploy,rs,pod` and finding which level has the nonzero desired/actual gap — `kubectl rollout history` shows the ReplicaSet revisions.
Follow-ups: You scaled the ReplicaSet manually. What happens next?
Where it lives in the course: labs/02-kubernetes-core

**Q33: What's in etcd and why shouldn't third parties write to it?**
All cluster state: every object, secrets, ConfigMaps, roles, endpoints. It's the single source of truth. External writes bypass auth/admission and can corrupt consumers' watches — that's why everything legitimately goes through the API server, and why etcd snapshots/backups matter more than almost any other backup in the cluster.
Follow-ups: How would you back up etcd on kind for a drill?
Where it lives in the course: labs/02-kubernetes-core

**Q34: What is CoreDNS and what breaks when it breaks?**
CoreDNS answers in-cluster DNS: `svc.ns.svc.cluster.local` → ClusterIP, headless Services → pod IPs, pod DNS, and external names via forwarders. When it breaks you see `no such host` in apps, cascading readiness failures, and weird "everything is fine but nothing resolves" symptoms. Scale: it's CPU-bound on query load and should run multiple replicas with a PDB.
Follow-ups: What does `ndots:5` do to your app's DNS lookups?
Where it lives in the course: labs/02-kubernetes-core

**Q35: Rolling update parameters — maxSurge and maxUnavailable.**
During a rollout the Deployment may exceed replicas by maxSurge (extra new pods) and drop below by maxUnavailable (old pods removed early). Defaults are 25%/25%; `maxUnavailable: 0, maxSurge: 1` is the safe production pattern — it never dips below desired count but needs one extra pod's worth of capacity. Note the repo's inference Deployment skips rolling entirely: `strategy: Recreate` because the model load is expensive and two copies would double RAM.
Follow-ups: When would Recreate be the *right* strategy in production?
Where it lives in the course: labs/02-kubernetes-core

## Workloads & scheduling (Q36–Q50)

**Q36: Deployment vs StatefulSet — when do you use which?**
Deployments are for stateless replicas — pods are interchangeable, any pod can die or move. StatefulSets give stable identity: ordered deployment/scaling, persistent names (postgres-0), stable DNS, and per-pod PVCs via volumeClaimTemplates. This repo uses a StatefulSet for postgres (`kubernetes/workloads/postgres-statefulset.yaml`); the API itself is a Deployment.
Follow-ups: What does the StatefulSet guarantee about a pod rescheduled to another node?
Where it lives in the course: labs/02-kubernetes-core

**Q37: Job vs CronJob?**
A Job runs pods to completion and retries until `backoffLimit`/completions succeed — the repo's `job-db-init.yaml` initializes the schema once. A CronJob creates Jobs on a cron schedule — `cronjob-report.yaml` for periodic reporting. Key knobs: `activeDeadlineSeconds` (hard stop), `concurrencyPolicy` (Allow/Forbid/Replace, so missed or overlapping runs don't stack).
Follow-ups: What does `concurrencyPolicy: Forbid` protect you from in a reporting CronJob?
Where it lives in the course: labs/02-kubernetes-core

**Q38: What is a DaemonSet and where have you used one?**
One pod per (selected) node, auto-added/removed as nodes join/leave, bypassing normal scheduling quotas. Uses: log collectors, node metrics, CNI agents. In this course node-exporter from kube-prometheus-stack runs as a DaemonSet and kube-proxy on every node by default.
Follow-ups: Why can't you HPA a DaemonSet? What gets you "scale with nodes" behavior instead?
Where it lives in the course: labs/02-kubernetes-core

**Q39: Explain HPA v2 end to end.**
The HPA controller (in kcm) queries the metrics API every 15 s, computes `desiredReplicas = ceil(currentReplicas × metric/target)`, and patches the scale subresource. The repo's HPA targets CPU utilization 60% with min 2 / max 5 (`kubernetes/scheduling/hpa.yaml`). Utilization is measured against *requests*, so no requests means HPA can't compute utilization.
Follow-ups: What happens if metrics-server is down? (Hint: desired stays put.)
Where it lives in the course: labs/04-security-scheduling

**Q40: How do you autoscale on custom metrics like queue depth or QPS?**
You need a metrics adapter exposing the metrics API (`custom.metrics.k8s.io`) backed by Prometheus — typically the prometheus-adapter or KEDA. KEDA is the simpler choice for event-driven scaling (queue length, lag, cron) and also scales to zero, which HPA can't.
Follow-ups: Why can't CPU-based HPA handle "100 waiting jobs"?
Where it lives in the course: labs/04-security-scheduling

**Q41: nodeSelector vs node affinity vs taints/tolerations?**
nodeSelector is a hard label match. Node affinity is the general form: hard (`requiredDuringSchedulingIgnoredDuringExecution`) or soft/`preferred` with weights, matchExpressions, and inter-pod affinity/anti-affinity. Taints live on nodes ("stay away unless...") and tolerations on pods ("I may go") — used for dedicated GPU nodes, control-plane protection, or spot pools.
Follow-ups: How do you *guarantee* pods land on GPU nodes and nothing else does?
Where it lives in the course: labs/04-security-scheduling

**Q42: What are topologySpreadConstraints?**
They spread pods across domains (hostname, zone, region) by bounding the skew — "at most maxSkew more pods on the busiest domain than the quietest." The repo's API Deployment spreads by `kubernetes.io/hostname` with maxSkew 1 and `ScheduleAnyway` — one worker can die and the API survives, on a two-worker kind cluster. Hard `DoNotSchedule` becomes a second anti-affinity and can wedge scheduling.
Follow-ups: maxSkew:1 with 3 pods and 2 nodes — what distribution?
Where it lives in the course: labs/04-security-scheduling

**Q43: What is a PodDisruptionBudget and when does it block?**
A PDB caps how many pods of an app may be *voluntarily* disrupted at once (drain, upgrades). The repo sets `minAvailable: 1` for the API. `kubectl drain` respects it: drain stalls until another replica is healthy elsewhere. It does not protect against involuntary outages (node crash), only voluntary ones.
Follow-ups: PDB says minAvailable 3, you have 3 replicas healthy — what does drain do?
Where it lives in the course: labs/04-security-scheduling

**Q44: What are initContainers for?**
Containers that run to completion, in order, before the main containers start — schema migrations, waiting on a dependency, fetching config, permissions fixups. They share volumes with the app containers, so a migration Job pattern (this repo uses a separate Job for db-init) or an initContainer both work; initContainers block the pod's readiness from ever becoming true until they pass.
Follow-ups: Why does a migration-as-initContainer lock rolling updates on failure?
Where it lives in the course: labs/02-kubernetes-core

**Q45: PriorityClass and preemption — how does the scheduler handle full nodes?**
Each priority class has a value; if a higher-priority pod can't be scheduled, the scheduler evicts lower-priority pods from a node to make room (preemption). Cluster-critical things (CoreDNS, kube-proxy, your ingress) get system classes so a burst of batch jobs can't starve them.
Follow-ups: What stops preemption from cascading endlessly?
Where it lives in the course: labs/04-security-scheduling

**Q46: Why do readiness probes affect traffic, not restarts?**
Readiness only controls whether the pod is in the Service endpoints — a failing readiness probe removes it from load-balancing but leaves it running. Liveness failures cause kubelet restarts. You see this when a Deployment looks fine but Endpoints are empty: the repo's `bad-probe` failure drill is exactly that (pod running, zero endpoints).
Follow-ups: A liveness probe flapping — what do you do?
Where it lives in the course: labs/02-kubernetes-core (+ failures/ drill `bad-probe`)

**Q47: When does a pod stay Pending forever?**
No node satisfies it: resources don't fit, taints without tolerations, unsatisfiable affinity/topology, or a PVC can't bind. `kubectl describe pod` ends with a `FailedScheduling` event naming the reason ("0/3 nodes available: 2 Insufficient cpu, 1 node(s) had untolerated taint").
Follow-ups: The fix list for "Insufficient memory" is usually not "add a node". What is it?
Where it lives in the course: labs/04-security-scheduling

**Q48: Recreate vs RollingUpdate strategy?**
RollingUpdate keeps the service up during version change; Recreate kills all old pods before starting new ones. Recreate is right when two versions must never coexist — single-writer databases, exclusive device access, or expensive duplicate resources like the inference Deployment's model load (two copies would use 4 GB on a 6 GB lab VM).
Follow-ups: What's the availability cost of Recreate and how do you mitigate it?
Where it lives in the course: labs/02-kubernetes-core

**Q49: How would you run a "one pod per zone" constraint?**
topologySpreadConstraints with `topologyKey: topology.kubernetes.io/zone`, maxSkew 1, `DoNotSchedule`, and minDomains — or pod anti-affinity keyed by zone. In the lab the workers are labeled `zone: z1`/`zone:z2` via the kind config specifically so these labs work without a cloud availability zone.
Follow-ups: What goes wrong with anti-affinity when you have 3 replicas and 2 zones?
Where it lives in the course: labs/04-security-scheduling

**Q50: Why must requests be set for HPA to work with CPU utilization?**
CPU utilization in HPA v2 is `currentCPU / requestedCPU` averaged over pods. With no requests the denominator is undefined and the HPA shows `targets: <unknown>/60%` and never scales. This is why the repo sets `requests: { cpu: 100m }` on the API and the HPA's 60% is meaningful.
Follow-ups: What does `kubectl describe hpa` show when metrics-server isn't installed?
Where it lives in the course: labs/04-security-scheduling

## Networking & storage (Q51–Q65)

**Q51: ClusterIP vs NodePort vs LoadBalancer vs headless?**
ClusterIP: virtual IP, cluster-internal only — the default. NodePort: exposes on `nodeIP:30000-32767`, reachable from outside if you can reach the node (this repo's Istio gateway is patched to NodePort 30080 → host :80 in kind). LoadBalancer: provisions a cloud LB. Headless (`clusterIP: None`): DNS returns pod IPs directly — used by StatefulSets for stable per-member identity.
Follow-ups: Why does NodePort imply ClusterIP?
Where it lives in the course: labs/03-networking-storage

**Q52: How does a Service connect selector to pods?**
The Service's selector matches pod labels; the endpoints controller writes matching ready pods into an EndpointSlice; kube-proxy (iptables/IPVS) programs DNAT from the ClusterIP to those pod IPs. A label mismatch gives you a Service that resolves but has zero endpoints — the classic "wrong-selector" failure in this repo's drills. `kubectl get endpointslice` is the fastest check.
Follow-ups: The Service resolves but times out — what three label pairs do you diff?
Where it lives in the course: labs/03-networking-storage (+ failures/ drill `wrong-selector`)

**Q53: What does in-cluster DNS look like for `api.app.svc.cluster.local`?**
CoreDNS maps the Service to its ClusterIP; a headless Service maps to pod IPs. Search domains let short names work: from the `app` namespace, `api`, `api.app`, and `api.app.svc.cluster.local` all resolve. The 5 ndots means a name with fewer than 5 dots is tried as an in-cluster name first — an external FQDN costs extra lookups.
Follow-ups: Why do resolv.conf search domains cause surprising external-DNS timeouts?
Where it lives in the course: labs/03-networking-storage

**Q54: What is a CNI and how do two pods on different nodes talk?**
The CNI plugin gives each pod a routable IP and wires up the dataplane. kind's default kindnet uses a simple overlay + NetworkPolicy enforcement (since kind v0.24) — no kube-proxy involvement in pod-to-pod. Cross-node traffic is encapsulated or routed depending on CNI; from the pod's view, every pod IP is flat and directly reachable, which is the Kubernetes network model.
Follow-ups: What's the Kubernetes network model in three rules?
Where it lives in the course: labs/03-networking-storage

**Q55: What is a NetworkPolicy and what are its two gotchas?**
A L3/L4 firewall for pods: select pods, allow ingress/egress by pod/namespace/IP-block + port. Gotcha one: it's only enforced if the CNI enforces (kind's kindnet does; many don't). Gotcha two: policies are additive-whitelist — once any policy selects a pod, unmatched traffic is denied. This repo locks the API to `frontend` + `istio-system`, and postgres to only the `api` pods on 5432.
Follow-ups: Write the default-deny-all for a namespace.
Where it lives in the course: labs/03-networking-storage

**Q56: Who routes to a Service and who decides which pod?**
Two different layers: the Service (kube-proxy/eBPF) picks one of the ready endpoints per connection; in-cluster clients hit `api.app` by DNS and land on a random ready pod. With Istio, the sidecar intercepts this and applies the VirtualService/DestinationRule rules (weights, subsets) at L7 — that's how this repo does 90/10 canaries without changing the Service.
Follow-ups: Why do even/uneven splits sometimes look wrong in a 200-request canary test?
Where it lives in the course: labs/03-networking-storage

**Q57: How do you debug "connection refused" vs "timeout" inside a cluster?**
Refused = TCP got RST; the pod is there but nothing listens on the port (wrong port, crash, wrong image). Timeout = packets dropped: NetworkPolicy, no endpoints, Service selector mismatch, or a broken CNI. Difference is diagnostic gold — refused points at the pod, timeout points at routing/policy.
Follow-ups: A pod curls another pod's IP directly and it works, but the Service times out — fault domain?
Where it lives in the course: labs/03-networking-storage

**Q58: Why headless Services and volumeClaimTemplates pair together for StatefulSets?**
Stateful members need stable, addressable identity: `postgres-0.postgres.app.svc` via the headless Service's DNS, and a PVC that follows the pod identity — `volumeClaimTemplates` creates `data-postgres-0` once and reattaches it wherever postgres-0 lands. Replace the pod, keep the data and the name.
Follow-ups: What is lost when you `kubectl delete pvc data-postgres-0`?
Where it lives in the course: labs/03-networking-storage

**Q59: PV vs PVC vs StorageClass?**
PV is the actual volume resource (or cloud disk); PVC is a namespace-scoped request ("1 Gi, ReadWriteOnce") that binds to a PV; StorageClass templates PVs for dynamic provisioning. In kind there's a `standard` dynamic provisioner, so a PVC with no explicit PV just works — which is why the postgres StatefulSet's claim doesn't name a PV.
Follow-ups: What reclaim policy keeps the data after PVC deletion?
Where it lives in the course: labs/03-networking-storage

**Q60: emptyDir vs configMap vs secret volumes?**
emptyDir: scratch disk scoped to the pod, dies with the pod (or with the container depending on medium). configMap/secret volumes project the object's data as files, updated live after kubelet sync — the standard way to inject non-image config, with secrets base64-encoded in etcd (not encrypted by default). Image config is for build-time; these are for runtime.
Follow-ups: Rotation of a secret — do the mounted files update? Do the env-var ones?
Where it lives in the course: labs/03-networking-storage

**Q61: Where does the load balancer *not* sit in kind?**
There's no cloud LB controller in kind; `LoadBalancer` Services stay Pending. The repo's workaround is kind's `extraPortMappings` on the control-plane node — NodePort 30080 on the container gets mapped to host port 80, so `http://localhost` reaches the Istio ingress gateway.
Follow-ups: What would you install to get real LoadBalancer IPs locally? (MetalLB.)
Where it lives in the course: labs/03-networking-storage

**Q62: What is EndpointSlice and why did it replace Endpoints?**
The older Endpoints object held all endpoints for a Service in one object — a write-storm risk with thousands of pods. EndpointSlice shards endpoints into groups of ~100, referenced by the Service, so big Services churn many small objects instead of one giant one, and dual-stack gets a cleaner model.
Follow-ups: What kubectl shows you the answer "my Service has no endpoints" fastest?
Where it lives in the course: labs/03-networking-storage

**Q63: Trace a request from your laptop to the API pod in the lab.**
Browser → `http://localhost` → kind hostPort :80 → containerPort 30080 on the control-plane container → NodePort 30080 on `istio-ingressgateway` Service → ingress gateway pod (Envoy) → VirtualService `api` route (90/10 v1/v2) → `api.app` ClusterIP → endpoint pod :8080 (via the pod's own envoy sidecar under mTLS) → FastAPI. Each hop is a distinct object with its own failure mode.
Follow-ups: Which hop do you check first when the gateway returns 503 NR anyway?
Where it lives in the course: labs/03-networking-storage

**Q64: What is sessionAffinity on a Service?**
`sessionAffinity: ClientIP` pins connections from the same source IP to the same pod (for the timeout window). Useful for stateful legacy apps; usually a smell for modern ones — it breaks with NAT'd clients and undermines spreading. Better answer: externalize session state or make requests stateless.
Follow-ups: Why does sessionAffinity rarely do what devs expect behind an ingress?
Where it lives in the course: labs/03-networking-storage

**Q65: How do readiness, endpoints, and rolling updates cooperate to give zero downtime?**
A new pod joins the Service endpoints only after its readiness probe passes; during rollout the old set shrinks within maxUnavailable while the new set grows. Because only ready pods are endpoints, traffic never lands on a cold container — provided the readiness probe actually tests the real dependency (DB reachable), which the repo's `/readyz` does.
Follow-ups: `/healthz` vs `/readyz` — why two endpoints?
Where it lives in the course: labs/03-networking-storage

## Kubernetes security (Q66–Q75)

**Q66: How does RBAC map a ServiceAccount to permissions?**
A pod runs as a ServiceAccount; RBAC binds that identity to Roles (namespace-scoped) or ClusterRoles via RoleBinding/ClusterRoleBinding. The repo gives the API the minimum it needs: a Role that can `get` only the `api-config` ConfigMap, bound to the `api` ServiceAccount. Token mounting: use `automountServiceAccountToken: false` when the app doesn't call the API server at all.
Follow-ups: Role vs ClusterRole — when do you need the latter?
Where it lives in the course: labs/04-security-scheduling

**Q67: What does a hardened pod securityContext look like?**
Pod level: `runAsNonRoot: true`, `seccompProfile: { type: RuntimeDefault }`. Container level: `allowPrivilegeEscalation: false`, `capabilities: { drop: [ALL] }`, `readOnlyRootFilesystem: true` when possible (the repo's API drops ALL and runs non-root; readOnly is false because of lab convenience). These four lines remove most container-escape primitives.
Follow-ups: Which one of these most often breaks real apps?
Where it lives in the course: labs/04-security-scheduling

**Q68: Are Kubernetes Secrets encrypted? What are your options?**
By default they're base64 in etcd — encoding, not encryption. Mitigations: enable etcd encryption at rest with an EncryptionConfiguration (KMS envelope), restrict API access and etcd access, use external secret stores (ESO + Vault/AWS SM), or Sealed Secrets/SOPS for GitOps. Also limit RBAC: `get` on a secret lets you read its data.
Follow-ups: Why is namespace-level isolation of secrets not enough?
Where it lives in the course: labs/04-security-scheduling

**Q69: How do you keep images trustworthy in the supply chain?**
Pin immutable tags or digests (the repo pins `incident-api:1.0.0`, never `latest`), scan images in CI, use minimal bases, sign with cosign and verify with an admission controller (Kyverno/OPA Gatekeeper, or Sigstore admission). The leak points are: unsigned registries, mutable tags, and admission that doesn't verify.
Follow-ups: What's wrong with `imagePullPolicy: Always` plus `latest`?
Where it lives in the course: labs/04-security-scheduling

**Q70: What are Pod Security Standards?**
Three built-in enforcement levels, applied per-namespace via labels: Privileged (anything), Baseline (blocks known escalations — host namespaces, privileged containers), Restricted (adds runAsNonRoot, seccomp, dropped caps). The repo's API pod spec is written to pass Restricted.
Follow-ups: What mode labels exist and how do you roll out without breaking workloads? (audit → warn → enforce)
Where it lives in the course: labs/04-security-scheduling

**Q71: Your pod must reach the Kubernetes API in-cluster. How, and how do you minimize risk?**
The pod gets the ServiceAccount token mounted at `/var/run/secrets/kubernetes.io/serviceaccount`, and KUBERNETES_SERVICE_HOST/PORT env vars point at the API server. Minimize: a Role with exactly the verbs/resources needed, a dedicated ServiceAccount per workload, and short List/Watch scopes — never default SA, never cluster-admin.
Follow-ups: Why is `default` ServiceAccount usage a finding in every security review?
Where it lives in the course: labs/04-security-scheduling

**Q72: How do you implement isolation between two teams on one cluster?**
Namespace per team + default-deny NetworkPolicies + RBAC scoped to the namespace + ResourceQuota/LimitRange per namespace (the repo provisions namespace + quota + LimitRange with Terraform in `lab-infra`) + admission policy. Each layer covers a failure mode the others don't: quotas stop resource hogging, netpol stops lateral movement, RBAC stops API tampering.
Follow-ups: What stops a teammate from reading another namespace's secrets?
Where it lives in the course: labs/04-security-scheduling

**Q73: What is an admission controller and which mutations does it enable?**
Plugins that intercept API server requests before persistence. Mutating ones (sidecar injection, defaults, policies) rewrite the object; validating ones (PSS, OPA/Kyverno, image signature checks) accept/reject. Istio's sidecar injector is a MutatingWebhook — the namespace label `istio-injection=enabled` triggers it.
Follow-ups: A validating webhook HTTP 500s — what happens to `kubectl apply`?
Where it lives in the course: labs/04-security-scheduling

**Q74: CIS benchmark — what's the cheapest high-yield subset?**
Disable anonymous auth, enable audit logging, restrict etcd access, no privileged containers, run as non-root, set seccomp, enable NetworkPolicy, restrict RBAC wildcard verbs, rotate credentials. In a managed cluster most control-plane items are the provider's job — the workload-level items (this course's securityContext/RBAC/netpol) are yours regardless.
Follow-ups: Why do audits care about `--anonymous-auth=false`?
Where it lives in the course: labs/04-security-scheduling

**Q75: How are mTLS and NetworkPolicy different as security layers?**
NetworkPolicy is L3/L4 identity = IP/pod — coarse, no crypto, enforced by the CNI. mTLS (Istio PeerAuthentication) is authenticated, encrypted L4 identity = workload certificate — enforced by the sidecar. They compose: netpol reduces who can reach the port, mTLS proves who's calling, AuthorizationPolicy decides what they may do. The repo runs STRICT mTLS on the API plus netpol plus an allow-from-istio-system authorization policy — three layers.
Follow-ups: Can an attacker bypass STRICT mTLS by curling the pod IP directly?
Where it lives in the course: labs/04-security-scheduling

## Helm & Kustomize (Q76–Q85)

**Q76: What problem does Helm solve, and what does a chart contain?**
Parameterizing and packaging Kubernetes manifests as a releaseable unit with values, templates, and release history. A chart has `Chart.yaml` (metadata), `values.yaml` (defaults), and `templates/` (Go templates). Upgrades embed history, so `helm rollback` is possible — plain `kubectl apply` has no equivalent.
Follow-ups: When is Helm the wrong tool?
Where it lives in the course: labs/05-helm-kustomize

**Q77: Values precedence in Helm?**
Chart defaults < `-f values-dev.yaml` < additional `-f` files in order (later wins) < `--set`. The repo ships `values-dev.yaml` and `values-prod.yaml`; per-environment differences (replicas, HPA on/off, resources) live there, not in the templates. `--set` is for one-offs, not for drift over time.
Follow-ups: Why is `--set` in CI a drift smell?
Where it lives in the course: labs/05-helm-kustomize

**Q78: helm template vs helm install — when do you use which?**
`helm template` renders YAML locally. CI runs it alongside `helm lint`. `helm install` and `helm upgrade` maintain release history for rollback. Piping rendered YAML to kubectl bypasses that history.
Follow-ups: What does `helm lint` catch that `helm template` doesn't?
Where it lives in the course: labs/05-helm-kustomize

**Q79: How do you roll back a Helm release?**
`helm history <release>` to list revisions, `helm rollback <release> <rev>` to restore. Helm re-applies the older manifests but doesn't magically restore data — a PVC is not a backup, and CRDs with conversion issues can block rollback. Rollback returns *manifests* to the old state; versioned databases need their own migrations discipline.
Follow-ups: Why is `helm rollback` after a destructive migration still a bad day?
Where it lives in the course: labs/05-helm-kustomize

**Q80: What is `_helpers.tpl` for?**
Named templates (`define`) reused across the chart: fullname, labels, selector labels, service account name. This keeps label patterns consistent across all manifests — consistency that matters because selectors and `helm.sh/chart` labels are how tools (Argo CD, NetworkPolicy, ServiceMonitor selectors) find your resources. The repo's ServiceMonitor selects `release: monitoring` and the dashboards use `grafana_dashboard` labels the same way.
Follow-ups: Why do selector labels and template labels need to be different helper outputs?
Where it lives in the course: labs/05-helm-kustomize

**Q81: Helm vs Kustomize — the core philosophical difference?**
Helm templates: you write YAML with `{{ }}` substitutions. Kustomize overlays: you write plain YAML bases and *patch* them per environment. Kustomize has no templating language; environments are declarative diffs. This repo uses both: the app as a Helm chart for release packaging, Kustomize overlays (`kustomize/overlays/dev|staging|prod`) as what Argo CD actually applies.
Follow-ups: Why does Kustomize age better in a GitOps flow?
Where it lives in the course: labs/05-helm-kustomize

**Q82: How does a Kustomize overlay work?**
A base `kustomization.yaml` lists resources; an overlay's `kustomization.yaml` references the base and adds namespace, name prefixes/suffixes, commonLabels, patches (strategic merge or JSON6902), and image tag overrides. `kubectl apply -k kustomize/overlays/dev` (or `kubectl kustomize` to render) applies the merged result. No substitution language — every overlay is auditable YAML.
Follow-ups: When do you choose JSON6902 patches over strategic merge?
Where it lives in the course: labs/05-helm-kustomize

**Q83: Why does the Argo CD Application point at a Kustomize overlay, not the Helm chart?**
Because the rendered YAML for a given environment is fully deterministic and reviewable — the Git repo is the source of truth, with no values-file resolution happening in the cluster. Argo CD can render Helm, but pointing at `kustomize/overlays/dev` (`gitops/application.yaml`) means `git diff` shows exactly what changes.
Follow-ups: What happens on a `helm dependency` subchart in GitOps?
Where it lives in the course: labs/05-helm-kustomize

**Q84: How does a DB migration job fit into a Helm chart?**
Two patterns: a Helm hook (`helm.sh/hook: pre-upgrade`) running a short Job before the release rolls — blocks the upgrade on migration success — or a standalone Job applied separately, which is less coupled and easier to retry. The repo uses a standalone `job-db-init.yaml` in raw-manifests flow; in Helm you'd usually make it a pre-install/pre-upgrade hook with `hook-delete-policy`.
Follow-ups: Hook vs initContainer migration — tradeoffs?
Where it lives in the course: labs/05-helm-kustomize

**Q85: What does Argo CD use to render, and does it matter?**
Argo CD has `helm template` and `kustomize build` built in (also jsonnet, plugins). It matters for drift promises: any post-rendering step (custom envsubst, `sed`) in CI breaks the loop's guarantee that git content == cluster content. Keep rendering inside the supported renderers so `argocd app diff` is honest.
Follow-ups: Why would you pin Argo CD's Helm/Kustomize versions in production?
Where it lives in the course: labs/05-helm-kustomize

## Terraform & IaC (Q86–Q95)

**Q86: Why manage Kubernetes namespaces and quotas with Terraform instead of kubectl?**
Because platform guardrails (namespaces, quotas, LimitRanges, RBAC) are long-lived, auditable, and cross-cluster — exactly what a plan/state/drift workflow is for. The repo's `terraform/local` manages a `lab-infra` namespace with a ResourceQuota and LimitRange. kubectl apply tells you nothing about drift; `terraform plan` does.
Follow-ups: Name a resource type you'd never put in Terraform on Kubernetes.
Where it lives in the course: labs/06-terraform-gitops

**Q87: Terraform plan/apply/state in one paragraph.**
`init` downloads providers/modules. `plan` diffs config vs state vs reality (refresh) and proposes actions. `apply` executes and writes state. State is Terraform's record of what it manages — local by default, remote (S3+lock, GCS, Terraform Cloud) for teams. Without state, Terraform can't map config resources to real ones and everything re-plans as create.
Follow-ups: Someone deleted a Terraform-managed resource by hand. What do you run next?
Where it lives in the course: labs/06-terraform-gitops

**Q88: Drift — how do you detect and fix it?**
`terraform plan` refreshes against the API server first, so out-of-band changes (someone scaled the deployment, deleted the namespace, edited the quota) show up as a diff. Fix by applying (reassert desired) or changing config to match reality. Terraform reasserts on apply — unlike GitOps, there's no continuous enforcement between plans.
Follow-ups: How is Terraform-style drift correction different from Argo CD self-heal?
Where it lives in the course: labs/06-terraform-gitops

**Q89: Data sources vs resources?**
Resources are managed — Terraform creates/updates/deletes them. Data sources are read-only lookups of existing things (a namespace created elsewhere, a cluster's CA cert, an AMI). Edge case to know: a data source that reads a resource in the *same* state creates a pointless dependency — just reference the resource.
Follow-ups: How do you read a ConfigMap managed outside Terraform?
Where it lives in the course: labs/06-terraform-gitops

**Q90: What do ResourceQuota and LimitRange do, and why Terraform them?**
ResourceQuota caps the *namespace's totals*: total CPU/memory requests/limits, object counts (pods, services). LimitRange sets *per-container* defaults and min/max. Without both, one team can fill a cluster and pods without requests behave unpredictably. The repo provisions `requests.cpu: 2, requests.memory: 4Gi, pods: 20` quota and per-container defaults (200m/256Mi limits, 50m/64Mi requests) in `terraform/local/main.tf` — guardrails applied before any workload lands.
Follow-ups: What happens to a pod with no memory request in a LimitRange namespace?
Where it lives in the course: labs/06-terraform-gitops

**Q91: What happens on `terraform destroy` and how do you protect stateful things?**
Destroy deletes everything in state, in dependency order. Protection: `prevent_destroy` lifecycle rules, keeping stateful resources (PVCs, databases) out of Terraform entirely or in a separate state, and treating destroy plans as code-reviewable artifacts. For the lab it's safe — `make nuke` deletes the whole kind cluster — but the discipline to not destroy a prod namespace is the platform-engineering habit being trained.
Follow-ups: How would you delete one resource without `destroy`? (targeted -destroy / state rm + config removal)
Where it lives in the course: labs/06-terraform-gitops

**Q92: How do you reuse Terraform across environments (dev/staging/prod)?**
Same root module, different `*.tfvars` per environment in CI, or separate workspaces / separate directories with a shared module. The lab keeps env separation in Kustomize overlays for the app and uses Terraform for shared guardrails — a realistic split: Terraform at the platform perimeter, Kustomize/Helm at the app layer.
Follow-ups: Workspaces vs directories-per-env — why do teams prefer directories?
Where it lives in the course: labs/06-terraform-gitops

**Q93: Secrets in Terraform?**
Never in `.tf` or committed `.tfvars`; never in state outputs marked non-sensitive. Sources: env vars (`TF_VAR_`), a `.tfvars` kept out of git, or a secrets backend (Vault, cloud SM) read at apply time. State itself contains plaintext of anything Terraform reads — so state is a secret and gets remote, encrypted, access-controlled storage.
Follow-ups: Why does `sensitive = true` on outputs not solve the state problem?
Where it lives in the course: labs/06-terraform-gitops

**Q94: How does the Terraform Kubernetes provider authenticate?**
By kubeconfig (`config_path` + `config_context`, here pinned to the lab context) or by in-cluster ServiceAccount. The gotcha: the provider connects at *plan* time, so plan needs cluster reachability — unlike CRD-driven tools (Crossplane) which always reconcile from inside the cluster. The repo pins provider `hashicorp/kubernetes ~> 2.37`.
Follow-ups: Why did provider versions move from `kubernetes_namespace` to `kubernetes_namespace_v1`?
Where it lives in the course: labs/06-terraform-gitops

**Q95: Terraform vs GitOps/Argo CD for the same resource?**
Terraform: push model, plan/apply cadence, great for long-lived infra with plan-time review. GitOps: pull model, continuous reconciliation, great for workloads that change often. Run both on the same resource and you get fighting control loops. Split by ownership: Terraform owns cluster-edge infra (namespaces, quotas, cloud resources), GitOps owns in-cluster applications.
Follow-ups: Where does Crossplane fit in this split?
Where it lives in the course: labs/06-terraform-gitops

## CI/CD & GitOps (Q96–Q105)

**Q96: CI vs CD vs GitOps — draw the boundaries.**
CI validates changes. This repo runs pytest, `docker build`, `helm lint` and renders all four overlays. CD delivers changes to an environment. In GitOps an in-cluster controller reads the desired state from Git and reconciles the cluster.
Follow-ups: Why is "CI pushes kubectl apply to prod" not GitOps?
Where it lives in the course: labs/06-terraform-gitops

**Q97: Why does the GitOps pull model beat the push model?**
Push needs cluster credentials in CI (blast radius: one leaked token = cluster admin) and has no self-heal after drift. Pull keeps credentials in the cluster (Argo CD's SA), gives continuous drift correction (`selfHeal: true` in the repo's Application), and has a full audit trail — every change is a git commit. The tradeoff: sync latency (~3 min poll by default) and an extra moving part.
Follow-ups: How do you make the sync faster than the default poll?
Where it lives in the course: labs/06-terraform-gitops

**Q98: Walk through this repo's GitOps flow end to end.**
Argo CD Core is installed in-cluster; a `git-server` Deployment in the `argocd` namespace hosts an in-cluster git mirror; `scripts/gitops-push.sh` port-forwards to it and pushes the repo as `git://git-server.argocd:9418/mirror.git`; the Application `incident-platform-dev` watches `path: kustomize/overlays/dev` at `targetRevision: main` and syncs with `automated: { prune: true, selfHeal: true }` into namespace `app`. In production you'd point repoURL at GitHub — the mirror keeps the lab self-contained.
Follow-ups: What does `prune: true` do that `selfHeal: true` doesn't?
Where it lives in the course: labs/06-terraform-gitops

**Q99: What does pruning enable and when is it dangerous?**
Prune deletes cluster resources that were removed from git — without it, deleted manifests linger forever. Dangerous when: a `kustomization.yaml` edit accidentally drops a resource you didn't mean to delete (StatefulSet + PVC), since automated sync will destroy it. Mitigation: `argocd.argoproj.io/sync-options: Prune=false` on stateful resources, review diffs before enabling automated prune.
Follow-ups: Why is `prune` extra dangerous with namespace-scoped Applications?
Where it lives in the course: labs/06-terraform-gitops

**Q100: An Argo CD app is OutOfSync. Give the diagnosis order.**
1) `kubectl -n argocd get applications` — Sync/Health columns. 2) Describe the app or `argocd app diff` — which resources differ? 3) Is it self-heal flapping (someone/something keeps changing the cluster: HPA scaling replicas that git also sets), a hook failing sync, or a CRD missing? The classic infinite-flap cause is an HPA or controller writing to a field that git also manages — exclude those fields via `ignoreDifferences`.
Follow-ups: HPA manages replicas, git says replicas: 2 — what do you do?
Where it lives in the course: labs/06-terraform-gitops

**Q101: How do you handle secrets in a GitOps repo?**
Options in increasing sophistication: environment injection outside git (what this lab does — DATABASE_URL lives in a Secret applied by scripts, not in the mirrored repo); encrypted-in-git (SOPS, SealedSecrets); external stores synced in (External Secrets Operator). The invariants: never plaintext in git, and decryption material stays out of the repo tree.
Follow-ups: SealedSecrets vs External Secrets — what changes at rotation time?
Where it lives in the course: labs/06-terraform-gitops

**Q102: What does the repo's GitHub Actions workflow actually gate on?**
Three jobs: `app` runs uv sync and pytest; `build` builds the image and runs `python -c "import app.main"`; `manifests` lints the Helm chart, renders dev values and runs `make kustomize-test`. Rendering alone cannot establish whether the cluster will admit a resource.
Follow-ups: What's missing that a real pipeline needs? (image push, tag immutability, deploy step.)
Where it lives in the course: labs/06-terraform-gitops

**Q103: Image tagging strategy for GitOps?**
Immutable, content-addressed tags: git SHA (or semver + SHA), never `latest`. GitOps needs a *file change* to trigger a sync — if the tag is mutable (`:latest`), updating the image isn't a git change, so the loop never fires. Tag the image with the short SHA, commit the tag bump into the overlay/kustomization, let Argo CD do the rest. The lab simulates this by building `:1.0.0`/`:2.0.0` locally.
Follow-ups: Why is "imagePullPolicy: Always + :latest" incompatible with GitOps?
Where it lives in the course: labs/06-terraform-gitops

**Q104: How do you roll back in GitOps?**
`git revert` the bad commit and let the loop converge — rollback is a git operation, so it's audited and reproducible. `argocd app rollback` also exists for emergencies but creates git/cluster divergence. Speed matters: know your convergence time (poll interval + render + rollout) because that's your recovery time objective.
Follow-ups: Why is reverting a migration-included commit still risky?
Where it lives in the course: labs/06-terraform-gitops

**Q105: How do you promote between environments in GitOps?**
Two schools: directories/branches per environment (this repo: `kustomize/overlays/dev|staging|prod`, CI renders all three, one application per env) vs a separate "image updater" that bumps tags per env. The promotion is a PR from dev overlay to staging overlay — human-reviewable, git-native, and the same `kubectl kustomize` output CI already validated.
Follow-ups: Why not just `kubectl apply` staging when you're in a hurry?
Where it lives in the course: labs/06-terraform-gitops

## Prometheus & Grafana (Q106–Q120)

**Q106: Prometheus pull model vs push — why pull?**
Prometheus scrapes `/metrics` endpoints on a schedule, discovered via ServiceMonitor/PodMonitor or scrape config. Pull gives you a single config for liveness (up==0 means both down and not-scraped), testable endpoints, and no client-side queuing complexity. The repo's app exposes `/metrics` on the same :8080 port, scraped every 15 s via `observability/prometheus/service-monitor-app.yaml`.
Follow-ups: When do you have to use Pushgateway or remote-write-from-app?
Where it lives in the course: labs/07-observability

**Q107: The four metric types with repo examples.**
Counter (monotonic up): `http_requests_total{method,path,status}`. Gauge (up/down): `http_requests_in_progress`. Histogram (bucketed obs, `_bucket`/`_sum`/`_count` series): `http_request_duration_seconds` with le buckets 0.01…10. Summary (client-side quantiles — usually avoided, little aggregation value server-side). The LLM metrics are a direct parallel: `llm_requests_total{result}`, `llm_request_duration_seconds`, `llm_tokens_generated_total`.
Follow-ups: Why is a summary's quantile not aggregable across instances?
Where it lives in the course: labs/07-observability

**Q108: rate() vs irate() on http_requests_total?**
`rate(http_requests_total[5m])` = average per-second increase over 5 minutes — the right choice for dashboards and alerts. `irate()` uses only the last two samples — catches spikes but is noisy. Both handle counter resets (pod restart) correctly by detecting the decrease and counting only forward motion.
Follow-ups: Why does rate()[5m] under-report a 10-second spike?
Where it lives in the course: labs/07-observability

**Q109: Write the p95 latency query used by this repo's alert.**
`histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket[5m])))` — the `sum by (le)` aggregates buckets across pods/paths, then histogram_quantile interpolates within the bucket where the 95th percentile falls. Accuracy is bounded by your bucket layout — that's the reason the buckets (0.01 → 10 s) were chosen around expected API latency.
Follow-ups: What p95 do you get if all requests take exactly 1s and your buckets are 0.5 and 2.5?
Where it lives in the course: labs/07-observability

**Q110: What does kube-state-metrics expose that the app exporter can't?**
Object-level cluster state: `kube_deployment_status_replicas_unavailable`, `kube_pod_container_status_restarts_total`, pod phase, resource requests per pod, HPA state. The app exporter only knows what the app sees; kube-state-metrics is the bridge between the Kubernetes API and Prometheus — the repo's `ApiReplicasUnavailable` alert reads exactly `kube_deployment_status_replicas_unavailable{namespace="app"}`.
Follow-ups: Why shouldn't kube-state-metrics metrics be high-cardinality by design?
Where it lives in the course: labs/07-observability

**Q111: Alertmanager's pipeline — group, dedupe, route, inhibit, silence.**
Alerts (with labels) arrive and get deduplicated, grouped by shared labels into one notification, routed by matchers to receivers (Slack/PagerDuty), silenced manually via time windows, and inhibited by other alerts (don't page "API down" when "cluster down" is already firing). Keep alert *labels* clean (severity, team) so routing is a config concern, not a code change.
Follow-ups: Why group by severity+namespace instead of per-alert paging?
Where it lives in the course: labs/07-observability

**Q112: What does prometheus-operator add over hand-written scrape config?**
CRDs: ServiceMonitor/PodMonitor describe *what* to scrape, PrometheusRule describes alert/recording rules, and the operator renders the giant Prometheus config for you. The repo sets `serviceMonitorSelectorNilUsesHelmValues: false` — monitors are selected by label (`release: monitoring` in the ServiceMonitor's labels) so the app team's monitor file doesn't fight the chart's defaults.
Follow-ups: Why is `serviceMonitorSelectorNilUsesHelmValues` a common "my ServiceMonitor is ignored" cause?
Where it lives in the course: labs/07-observability

**Q113: What's cardinality and why does it kill Prometheus?**
Cardinality = number of distinct label-combination series. Each unique combo is a time series in memory; labels with unbounded values (user IDs, path with IDs, URLs) explode memory and crash Prometheus. Rule: metric label = bounded enum (method, status code class); never identity. The repo labels by `path` — fine here because routes are fixed; a path with incident IDs would be a bomb.
Follow-ups: Rewrite /incidents/{id} labeling so cardinality stays bounded.
Where it lives in the course: labs/07-observability

**Q114: Why is retention only 2 hours in this lab, and what changes in production?**
`observability/prometheus/values.yaml` sets `retention: 2h` because Prometheus lives on a 6 GB lab VM — storage is the constraint. In production you keep weeks locally and ship long-term to remote storage (Thanos, Mimir, VictoriaMetrics, cloud monitoring) with downsampling. Retention is a cost/need decision; alerting must not depend on long retention.
Follow-ups: What breaks in PromQL when retention is 2h and you query `[24h]`?
Where it lives in the course: labs/07-observability

**Q115: How are Grafana dashboards provisioned in this repo?**
The grafana sidecar watches ConfigMaps with label `grafana_dashboard` (set in `observability/prometheus/values.yaml`) and auto-loads them — the JSON in `observability/grafana/dashboards/` (app.json, ai.json) is mounted via such ConfigMaps by the setup script. Provisioning beats UI-built dashboards because it's reviewable, versioned, and survives pod restarts. Same for datasources via the chart's `grafana.additionalDataSources`-style values.
Follow-ups: What happens to a dashboard when the ConfigMap is deleted?
Where it lives in the course: labs/07-observability

**Q116: How do you unit-test alert rules?**
`promtool test rules` with a YAML test file: input series, evaluation interval, expected `alertname`/labels at each step. The repo's rules (`observability/prometheus/alert-rules.yaml`) are testable this way — HighHttp5xxRate >5% over 5m, HighP95Latency >500ms over 5m, InferenceUnavailable on `llm_requests_total{result="error"}`. Testing rules before deployment prevents the classic "alert never fires because the expression was wrong."
Follow-ups: What rule property does `for:` change that the test must model?
Where it lives in the course: labs/07-observability

**Q117: SLI/SLO and burn rate alerts?**
SLI: a measurable property ("share of requests under 500 ms and 2xx"). SLO: the target (99.9% over 30 days). Burn-rate alerting fires when you're consuming error budget faster than sustainable — e.g. 14.4× budget consumption pages now, 6× tickets. Multiwindow (1h+5m) + multi-burn-rate alerts are the standard Google pattern to cut paging noise.
Follow-ups: Why not just alert on "p95 > 500ms"?
Where it lives in the course: labs/07-observability

**Q118: Histogram query gotchas you check before trusting p95/p99?**
(1) Aggregate `sum by (le)` before `histogram_quantile` — quantiles of quantiles are meaningless. (2) Buckets must cover your latency range, else quantile = worst bucket ceiling. (3) Counter resets across many pods need `rate` over enough window. (4) Percentiles hide multimodal distributions — a p99 that's fine can hide a broken 1%.
Follow-ups: Why is p100/max latency signal lost in histograms?
Where it lives in the course: labs/07-observability

**Q119: What does OpenTelemetry add next to Prometheus, and where does Jaeger fit?**
Prometheus answers "how much/how often" (metrics); tracing answers "where did this request spend time" — the `telemetry.maybe_instrument(app)` in the repo wires OTel into FastAPI when `OTEL_EXPORTER_OTLP_ENDPOINT` is set, exporting spans to a collector/Jaeger (`observability/opentelemetry/jaeger.yaml`). Mesh-side, Istio generates spans at every hop, stitched by trace headers.
Follow-ups: What's the sampling decision service for a 100k-RPS system?
Where it lives in the course: labs/07-observability

**Q120: Availability math: what does 99.9% actually allow?**
99.9% ≈ 43.8 minutes downtime/month. 99.95% ≈ 21.9 min. 99.99% ≈ 4.4 min. This drives architecture: 99.9% fits a single-region active-passive with fast failover; four nines needs active-active with health-checked routing and rehearsed failover. These numbers belong in the SLO doc, not the marketing page.
Follow-ups: Two sequential dependencies at 99.9% each — the composite availability?
Where it lives in the course: labs/07-observability

## Istio & service mesh (Q121–Q135)

**Q121: What problem does a service mesh actually solve?**
Cross-cutting networking concerns per-workload without app code changes: mTLS between services, L7 traffic management (canaries, retries, timeouts, fault injection), and consistent telemetry. Without a mesh each service implements retries/timeouts/metrics itself, inconsistently; with a mesh, the sidecar proxy owns it. Cost: operational complexity and per-pod resource overhead.
Follow-ups: Which of those three wins *alone* justifies a mesh at 5 services?
Where it lives in the course: labs/08-istio

**Q122: Istio's architecture: istiod, sidecars, gateway.**
istiod is the control plane — reads Kubernetes + Istio CRDs and pushes xDS config to every Envoy. The data plane: a sidecar Envoy injected per pod (via the `istio-injection=enabled` namespace label) intercepts pod traffic with iptables. The ingressgateway is a standalone Envoy deployment terminating external traffic (this repo's gateway Service is NodePort 30080, mapped to host :80 by kind).
Follow-ups: What breaks everywhere during an istiod outage?
Where it lives in the course: labs/08-istio

**Q123: Gateway vs VirtualService vs DestinationRule in this repo.**
Gateway `api-gateway`: terminates external HTTP on port 80, hosts `*`, attached to istio-ingressgateway. VirtualService `api`: routing rules for traffic through that gateway — the weighted subset split. DestinationRule `api`: defines subsets (`v1`/`v2` by the `version` label) and per-host policies (connection pool, outlier detection: 3 consecutive 5xx → eject 15 s). Think listener → route → cluster.
Follow-ups: Where do retries and timeouts live?
Where it lives in the course: labs/08-istio

**Q124: How do you send 10% of traffic to v2 and verify it?**
Apply `istio/traffic-management/canary.yaml` — VirtualService with 90 v1 / 10 v2 weights; DestinationRule subsets select by the `version` label on the two Deployments (`istio/versions-v1.yaml`, `versions-v2.yaml`). Verify with the repo's `scripts/canary-test.sh 200` — 200 requests through the gateway show roughly a 90/10 observed split (binomial noise expected). Reset with `kubectl apply -f istio/gateway/virtual-service.yaml`.
Follow-ups: 200 requests gave 24 v2 hits — is the config wrong? (No — 10% ± noise.)
Where it lives in the course: labs/08-istio

**Q125: Why is an Istio canary better than a plain Kubernetes rolling update?**
A rolling update changes *which pods exist*, not *which traffic fraction goes where* — with 3 old pods and 1 new pod you get 25% on the new version whether you like it or not. Weighted routing decouples deployment size from traffic share, and rollback is a config change (one `kubectl apply`, back to 100/0) with no pod churn.
Follow-ups: When do you still want header-based routing on top of weights?
Where it lives in the course: labs/08-istio

**Q126: mTLS PERMISSIVE vs STRICT, and how do you migrate?**
PERMISSIVE accepts both plaintext and mTLS (migration mode); STRICT rejects plaintext — the repo's `peer-authentication-strict.yaml` applies STRICT to the `api` workload selector, so anything without a sidecar (or the gateway's cert chain) is refused. Migration pattern: install mesh everywhere with injection → observe with PERMISSIVE + Kiali ("no lock icon" edges) → fix stragglers → flip STRICT. That's exactly the mtls-migration upstream doc's path.
Follow-ups: `destinationRule` `tls.mode: ISTIO_MUTUAL` — where is it needed?
Where it lives in the course: labs/08-istio

**Q127: What does an AuthorizationPolicy do, and what's on the repo's API?**
L7 authorization on mTLS identity: who (principal/namespace/SA) can do what (method/path) to selected workloads. The repo allows traffic to `api` only from the `istio-system` namespace (the gateway) and from inside `app` (east-west). Allowed-by-default vs deny-by-default: once an AuthorizationPolicy selects a workload, unmatched requests are denied — same additive-whitelist model as NetworkPolicy, but at L7 with identity.
Follow-ups: Why does a health check from kubelet fail under STRICT mTLS + authz?
Where it lives in the course: labs/08-istio

**Q128: What is fault injection for, and what does the lab inject?**
Deliberately breaking traffic to prove resilience: HTTP delays (is your timeout/retry budget real?) and aborts (does the caller degrade gracefully?). `istio/traffic-management/fault-injection.yaml` can inject a fixed delay or HTTP 500 on a percentage of requests; `timeout.yaml` enforces per-route timeouts. You validate that the API surfaces a degraded experience instead of a hang — this is the outage rehearsal layer.
Follow-ups: What misconfiguration makes fault injection dangerous in prod?
Where it lives in the course: labs/08-istio

**Q129: Outlier detection vs Kubernetes liveness probes?**
Outlier detection (DestinationRule: 3 consecutive 5xx → eject 15 s) ejects a *specific endpoint* from the mesh load balancer — traffic-level, per-hop, per-route. It does not kill the pod; liveness probes restart unhealthy pods. Different layers: eviction stops traffic to a bad instance quickly; liveness fixes the instance itself.
Follow-ups: What failure mode do retries + outlier detection hide from the caller?
Where it lives in the course: labs/08-istio

**Q130: When should you not adopt a service mesh?**
Few services, no mTLS requirement, no L7 traffic management needs — the operational and cognitive cost (sidecar resources, iptables interception, debugging `istioctl proxy-config`) exceeds the benefit. The spiritual rule: adopt a mesh to solve a named problem, not to have one. Alternatives: Gateway API alone, or in-app library standards.
Follow-ups: What's the debugging tier-list when an Istio route misbehaves?
Where it lives in the course: labs/08-istio

**Q131: Sidecar vs ambient mesh?**
Sidecar: an Envoy per pod (what this repo runs) — full features, per-pod memory/CPU overhead, pod restart needed for injection changes. Ambient: node-level ztunnel for L4 + optional waypoint proxies for L7 — no sidecars, cheaper, newer. Solo's ambient-mesh labs are the learning path; the traffic-management concepts (VirtualService weights, subsets) carry over either way.
Follow-ups: Which Istio features require waypoint (L7) in ambient?
Where it lives in the course: labs/08-istio

**Q132: How do you observe a canary release in a mesh?**
Kiali (installed by the repo's `istio-setup.sh`) shows the live traffic graph split; request-level metrics from the sidecars land in the bundled Istio Prometheus (`istio_requests_total{destination_version=~"v1|v2"}`). You compare error ratio and latency between subset labels — that comparison is the canary decision signal, more than raw traffic share.
Follow-ups: Which istio_requests_total label tells v1 from v2?
Where it lives in the course: labs/08-istio

**Q133: What's the rollback plan if the 10% canary fires alerts?**
Immediate: `kubectl apply -f istio/gateway/virtual-service.yaml` — back to 100% v1, one object, no pod churn, seconds. Then debug v2 behind a separate header-matched route or in staging. The canary pattern's whole value proposition is that rollback speed is bounded by "apply one YAML" rather than "roll out new pods".
Follow-ups: Can you do the same rollback if the failure is a DB migration?
Where it lives in the course: labs/08-istio

**Q134: A service returns 503 through the gateway but works via port-forward. Mesh debugging drill?**
Order: `istioctl analyze` for config errors → `istioctl proxy-config routes/listeners/clusters` on the gateway pod to see if the route exists → check DestinationRule subsets match actual pod labels (`version: v1` on the pods?) → endpoints under the Service → AuthorizationPolicy/PeerAuthentication (mTLS mismatch shows as 503 or connection reset) → Envoy logs on the gateway (`kubectl logs deploy/istio-ingressgateway`). The "gateway 503, direct works" pattern is almost always subset/label or mTLS mismatch.
Follow-ups: What do `istioctl proxy-config clusters` output fields mean?
Where it lives in the course: labs/08-istio

**Q135: How does the ingress gateway in kind expose http://localhost?**
`istio-setup.sh` patches `istio-ingressgateway` Service to NodePort 30080; kind's `extraPortMappings` maps containerPort 30080 on the control-plane node container to host port 80. So browser → localhost:80 → node container :30080 → kube-proxy NodePort → gateway pod. That's why `curl -H 'Host: *' http://localhost/incidents` works in the lab.
Follow-ups: What changes for TLS, and where do the certs come from?
Where it lives in the course: labs/08-istio

## AI infrastructure & platform engineering (Q136–Q150)

**Q136: Why llama.cpp + Qwen2.5-0.5B GGUF Q4_K_M on CPU for this lab?**
The model fits the budget: ~491 MB Q4_K_M quantization (4-bit, k-quants — the best speed/size tradeoff for llama.cpp on CPU), deterministic download (`ai-platform/download-model.py` verifies SHA256), OpenAI-compatible server out of the box, no GPU required on a 6 GB colima VM. In production you'd move to GPU + vLLM; the interfaces the app talks to stay identical.
Follow-ups: What does Q4_K_M quantizing cost you in quality vs FP16?
Where it lives in the course: labs/09-ai-inference

**Q137: Why does the inference Deployment use strategy: Recreate and a 60-failure startup probe?**
Model load takes tens of seconds on CPU, and two copies of the server would break the memory budget — so no rolling update, and a generous `startupProbe` (failureThreshold 60 × 5 s = up to 5 minutes) protects the slow start from the liveness probe. Note: startup probe ≠ readiness probe; readiness gates traffic, startup buys boot time.
Follow-ups: What's the difference between startup and readiness here?
Where it lives in the course: labs/09-ai-inference

**Q138: How does the app call the model, and how does config move it between environments?**
The FastAPI app calls `INFERENCE_URL` (default `http://localhost:8090/v1` for local, `http://inference:8080/v1` in-cluster) at the OpenAI-compatible `/v1/chat/completions` endpoint with a 10 s timeout (`LLM_TIMEOUT_SECONDS`). Moving environments is a ConfigMap change — the inference API surface doesn't change between llama.cpp and vLLM, which is the point of an OpenAI-compatible adapter.
Follow-ups: What goes wrong if inference latency crosses 10 s?
Where it lives in the course: labs/09-ai-inference

**Q139: Where do GPU costs actually go and what are the levers?**
Cost drivers: GPU-hours at idle, over-provisioned replicas, oversized models, unbatched requests. Levers in order of ease: smaller models, quantization (Q4 vs FP16), batching (vLLM's continuous batching), autoscaling to demand (KEDA/Knative scale-to-zero for dev), caching frequent prompts/summaries, spot GPUs for stateless inference. The lab teaches measurement first: `ai-platform/benchmark.py` gives you tokens/s before you touch a GPU SKU.
Follow-ups: Why is "scale to zero" wrong for user-facing inference?
Where it lives in the course: labs/09-ai-inference

**Q140: What observability does the AI path add?**
Custom metrics on the app: `llm_requests_total{result}`, `llm_request_duration_seconds`, `llm_tokens_generated_total`; an alert (`InferenceUnavailable`) on error-rate; a Grafana AI dashboard. Pattern holds in production: request rate/latency/errors (RED) per model + token throughput + queue depth (vLLM) + GPU util/memory. Tracing ties an HTTP request to its inference span.
Follow-ups: Why alert on error-rate and not p99 for inference?
Where it lives in the course: labs/09-ai-inference

**Q141: How do you schedule GPU pods in Kubernetes?**
Device plugin (NVIDIA) advertises `nvidia.com/gpu` as an allocatable resource; pods request it in limits; the scheduler matches; taints/tolerations or node labels keep CPU work off GPU nodes; MIG or time-slicing shares physical GPUs. Kind/Apple-silicon labs can't run this — which is exactly why this course keeps models CPU-sized.
Follow-ups: What does fractional-GPU sharing break in isolation?
Where it lives in the course: labs/09-ai-inference

**Q142: How would you validate an inference change before rollout?**
Offline: `ai-platform/evaluation.py` runs prompts against the served endpoint and checks output quality/cost — same shape as CI evals with a golden set. Online: canary the inference Deployment the same way you canary the API (its own VirtualService), and roll back on eval-score or error-rate regression. The trick is that model changes are config to the app — so apply the same release discipline as code.
Follow-ups: What is a golden set and why does it go stale?
Where it lives in the course: labs/09-ai-inference

**Q143: What is platform engineering, actually?**
Treating the internal tooling as a product: paved paths, templates, self-service, and sensible defaults so app teams ship without learning the whole stack. The concrete deliverables look like this repo: a standard Dockerfile pattern, standard manifests, a chart, overlays per env, an Argo CD app template, pre-built dashboards and alerts, and quotas. The CNCF platform-engineering maturity model scores you on adoption, interfaces, operations, and measurement.
Follow-ups: What signals say your platform is becoming a ticket queue instead?
Where it lives in the course: labs/09-ai-inference

**Q144: Control loops everywhere — connect k8s, HPA, Argo CD, and Istio.**
All the same pattern: desired state declared, observed state measured, controller closes the gap continuously. Kube controllers reconcile specs; HPA reconciles replica count to metrics; Argo CD reconciles cluster to git (`selfHeal`); Istio's istiod reconciles sidecar config to CRDs. Understanding it as one pattern (level-triggered reconciliation) is the senior-level answer vs remembering components.
Follow-ups: What happens when two controllers own the same field?
Where it lives in the course: labs/09-ai-inference

**Q145: Multi-tenancy on one cluster — the minimum kit?**
Namespaces per tenant + default-deny NetworkPolicies + RBAC scoped per namespace + ResourceQuota/LimitRange per tenant + admission policy (PSS Restricted) + per-tenant cost/showback (labels + metrics). The Terraform module in this repo is the shape of that kit: one namespace, quota, and default limits as code. Add audit logging and a policy engine (Kyverno) for production shape.
Follow-ups: Where does noisy-neighbor CPU throttling hide in a shared cluster?
Where it lives in the course: labs/09-ai-inference

**Q146: When would you *not* put LLM inference inline on the request path?**
When the model's tail latency or flakiness breaks the synchronous SLO — the lab's 10 s timeout already suggests the answer. Alternatives: async with a job queue + polling, precomputed/cached summaries for hot content, or degraded-mode fallback (return the incident without a summary) — which the app does on inference errors (counted by the `llm_requests_total{result="error"}` metric and alerted).
Follow-ups: What's the fallback UX when inference is the main feature?
Where it lives in the course: labs/09-ai-inference

**Q147: How is serving an LLM different from serving a web API?**
State weight: model artifacts (CPU llama.cpp is the easy case; GPU models are GBs and minutes to load), precious nodes (GPU scarcity), batching economics (throughput vs latency tradeoff), and slow cold starts. Operational differences: canaries must measure *output quality* as well as latency/errors; scaling is bottlenecked by memory/GPU, not CPU.
Follow-ups: Why is RPS the wrong autoscaling signal for LLM serving?
Where it lives in the course: labs/09-ai-inference

**Q148: How do you keep a 30-microservice system observable?**
The pattern this repo teaches, scaled: every service exposes /metrics in the same shape (RED), one ServiceMonitor per service via prometheus-operator label selection, dashboards provisioned from JSON, alert rules as PrometheusRule CRDs, mesh-generated traffic metrics for cross-service views, and tracing for causal chains. Consistency beats completeness — same metrics names, same labels, same dashboard layout.
Follow-ups: How do you avoid a dashboard per service at 30 services?
Where it lives in the course: labs/09-ai-inference

**Q149: What belongs in a golden-path template for a new service?**
Base Dockerfile pattern, Deployment with probes/securityContext/requests, Service, ServiceAccount + minimal RBAC, NetworkPolicy, HPA defaults + PDB, ServiceMonitor, alert rules, Argo CD Application entry, and CI wiring. This repo is effectively that template broken into its teaching pieces — assembling it is what "the platform team's output" looks like.
Follow-ups: Which part do you make mandatory vs default-overridable?
Where it lives in the course: labs/09-ai-inference

**Q150: Why does the repo verify the model's SHA256, and what's the chain of trust?**
`download-model.py` verifies SHA256 before serving — model files are huge, downloads fail silently, and supply-chain attacks on model weights are real (pickle exploits / malicious adapters). Chain: commit pins the expected hash → downloader verifies → image bake includes the verified artifact → K8s admission verifies the image signature. Each link is boring; skipping one is how supply-chain incidents happen in AI infra.
Follow-ups: Why is SHA256 insufficient without signed source?
Where it lives in the course: labs/09-ai-inference

## System design & troubleshooting scenarios (Q151–Q160)

**Q151: "Pods are Running but users get 502s." Talk me through it.**
Running != ready: check `kubectl get pods` READY column, then `get endpoints` for the Service — empty endpoints means readiness is failing (the repo's `bad-probe` drill exactly: bad probe path/port). Then `describe pod` for probe events; then the Service selector vs pod labels (`wrong-selector` drill); then `curl` from inside a pod to bypass layers. Order data: pod → endpoints → service selector → traffic path.
Follow-ups: What about when the Service selector matches but traffic still fails?
Where it lives in the course: labs/04-security-scheduling + failures/ drills

**Q152: Node went NotReady at 3am. Recover and then guarantee it doesn't repeat.**
Recover: `kubectl describe node` (conditions + last heartbeat), `kubectl get pods -o wide` on the node, cordon+drain when the node is reachable, and let PDBs keep the app up. Prevent: eviction-threshold tuning, resource requests set (so QoS classes are fair), monitoring node exporter's memory/disk, and auto-repair (node problem detector + draino or cloud auto-healing). Then runbook: the diagnosis order becomes the runbook.
Follow-ups: What is the logging clue that it was an eviction, not a crash?
Where it lives in the course: labs/02-kubernetes-core

**Q153: Design a zero-downtime deploy for a schema-breaking DB change.**
Expand-migrate-contract: deploy app v(n) compatible with both schemas → expand migration (add columns/tables, backfill) → deploy app v(n+1) writing both/reading new → contract migration later (drop old). Never a single-step breaking change. Rollback at each phase is "deploy previous", never "restore backup". Then: canary v(n+1) at 10% with Istio, eval on errors/latency, rachet up. Backfill as a K8s Job with throttling.
Follow-ups: Where do locks fit in the backfill strategy on Postgres?
Where it lives in the course: labs/04-security-scheduling + labs/08-istio

**Q154: CrashLoopBackOff on a new image. First three commands and why.**
1) `kubectl get pods -n app` — identity, restarts, status. 2) `kubectl logs <pod> --previous` — the *last* container's logs, because the current one usually hasn't logged before dying (the repo's `crashloop` drill). 3) `kubectl describe pod` — exit code and events: 137 = OOM/killed, 1 = app error, image pull errors visible here. That order goes logs → exit code → resources, wrong order wastes time.
Follow-ups: Exit code 127 vs 1 vs 137: different diagnoses?
Where it lives in the course: labs/04-security-scheduling + failures/ drills

**Q155: ImagePullBackOff on one pod of three.**
`kubectl describe pod`: wrong name/tag (typo — `wrong-image` drill), registry auth (imagePullSecrets missing/expired), network egress blocked, or rate-limit. One-vs-three distinction: a single odd pod often means a node-level issue (that node's containerd broken or its credential helper) — the repo drill's version is a wrong tag in the spec.
Follow-ups: Why does imagePullPolicy IfNotPresent hide this locally?
Where it lives in the course: labs/04-security-scheduling + failures/ drills

**Q156: Users report slowness; p95 alert is quiet. What's mismatched?**
Percentile math: the histogram's `sum by (le)` aggregates all paths — a slow-but-rare endpoint drowns in the average. Fix: label by path (bounded), alert per path class, add Apdex or user-timing, and check inference latency (`llm_request_duration_seconds`) separately from http. Also verify scrape staleness — quiet dashboards can be missing data, not good behavior.
Follow-ups: What changes to the alert query when a single route is expensive?
Where it lives in the course: labs/07-observability

**Q157: Argo CD shows the app Healthy+Synced but the change isn't live.**
Check the Application's actual synced revision vs expected commit (`argocd app get` / `kubectl -n argocd get app -o yaml | grep revision`) — the lab pushes to an in-cluster mirror, so if `gitops-push.sh` didn't run the mirror is stale. Then confirm `path:` — the app renders `kustomize/overlays/dev`; a change in `base/` only lands if the overlay includes the base (it does, but a dropped include breaks it). Then prune: did automated prune remove it? Last: check managed-resources diff.
Follow-ups: What is the health-vs-sync distinction that makes "Synced ✓, Effect ✗" possible?
Where it lives in the course: labs/06-terraform-gitops

**Q158: Design guarded rollouts at scale: canary + metric gates.**
Stages: 0% deploy (shadow) → 1% → 10% → 50% → 100%, each gated on error rate < x% and latency < y vs baseline, with automatic rollback. Argo Rollouts does this with AnalysisRuns against Prometheus — the same primitives this repo teaches by hand with Istio weights + Prometheus alerts + `canary-test.sh`. In the interview: name the stages, the gate metrics, the decision window, and who's watching.
Follow-ups: What's the analysis-vs-observation difference that makes auto-gates safe?
Where it lives in the course: labs/08-istio

**Q159: Design the inference autoscaling strategy for this platform.**
Signals: `llm_request_duration_seconds` latency, `llm_requests_in_progress` equivalent (concurrency), CPU on inference pods. Strategy: HPA on CPU has wrong dynamics (load is memory-bound and startup is slow) — use KEDA on queue depth or Prometheus-based scaler on concurrency; scale-up must tolerate cold-start via warm pool/margin; cap replicas to protect the budget. In the lab: it's single-replica Recreate — the teaching point is *why* scale-to-zero is wrong for the synchronous path.
Follow-ups: What's the cold-start math: how many requests can tolerate a 45 s scale-up?
Where it lives in the course: labs/09-ai-inference

**Q160: You inherit this platform. First 30 days of reliability work?**
Week 1: verify the safety nets — alerts fire (Inject a failure, watch Alertmanager), backups exist (postgres dump, etcd snapshot), runbooks for the top 3 failures (`failures/` drills map exactly). Week 2: SLOs for the API + inference paths with burn-rate alerts; capacity review from Prometheus (requests vs usage per pod). Week 3: progressive delivery on every deploy (canary as the default). Week 4: game day — run the failures drills as a team, fix the runbook gaps. Evidence over esteem: the `failures/` drills are the test of whether the org owns its stack.
Follow-ups: Which week-1 item most often fails a real audit?
Where it lives in the course: labs/07-observability + labs/08-istio + failures/
