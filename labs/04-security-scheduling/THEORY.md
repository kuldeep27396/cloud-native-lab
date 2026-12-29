# 04 — Security & scheduling: probes, resources, autoscaling, RBAC

[Course](../README.md) / [04 · Security and scheduling](README.md) / **1 of 3 · Theory**

## The problem this solves

A perfectly-packaged app still fails in production: the database takes 30s to
be ready and the load balancer 502s the cold-start; one chatty neighbor eats the
node's memory and the kernel kills your pod; a bad node dies and takes both
replicas with it; and every pod runs with cluster-admin because "it worked in
dev." These are the failure classes Kubernetes has explicit, declarative answers
for, and pretending they're not real is how you discover them at 3am.

## How it works internally

**Probes** are kubelet-executed checks:

- **startupProbe** — gates the other two; for slow starters. While it fails,
  liveness/readiness don't run. Kills the "first start needs 30s" class.
- **readinessProbe** — controls whether the pod is in the Service's
  EndpointSlice. Failed = pod alive but receives no traffic.
- **livenessProbe** — failed = kubelet restarts the container. Use it only for
  deadlocks; don't recycle on a transient dependency hiccup.

**Resources.** `requests` are what the scheduler uses to place the pod (and what
QoS tiers are derived from). `limits` set the cgroup ceiling: exceeding CPU
throttles; exceeding memory kills the container (`OOMKilled`).
`requests: {cpu: 100m, memory: 128Mi}`, `limits: {memory: 512Mi}` in this repo
means: guaranteed 0.1 CPU + 128Mi; allowed up to 512Mi RAM.

**HPA.** The Horizontal Pod Autoscaler watches a metric (CPU utilization of
requests, or custom metrics) and scales replicas between min and max. It needs
the Metrics API — that's why `scripts/setup-metrics-server.sh` exists.

**PDB.** A PodDisruptionBudget (`minAvailable: 1`) is the contract that allows
*voluntary* disruptions (drains, upgrades) to keep availability: the eviction
API refuses to drop below the minimum. With 2 replicas and `minAvailable: 1`,
drain may evict one pod at a time.

**Spread.** `topologySpreadConstraints` in the api Deployment (`maxSkew: 1`,
`topologyKey: kubernetes.io/hostname`) prevents both replicas living on one
worker. Kind's two workers are labeled `z1`/`z2` for this reason.

**RBAC.** A ServiceAccount gets a token; Roles/RoleBindings grant verbs on
resources *in one namespace*. The api only needs to read its own ConfigMap —
so `kubernetes/security/rbac.yaml` grants exactly `get` on `api-config`.

```
                    deployment/api
                    ┌──────────────┐
   startupProbe ──► │  container   │  ◄── livenessProbe  (restart on fail)
   readinessProbe─► │  (pod IP)    │
                    └──────┬───────┘
                           │ Ready?
                           ▼
              EndpointSlice ────► Service api
                    ▲
           PDB minAvailable=1 protects the eviction path
           HPA scales 2..5 based on CPU utilization of requests
           RBAC: api can GET configmap/api-config and nothing else
```

## How this maps to the repo and to a platform team

In this repo, `kubernetes/fundamentals/deployment.yaml` already has all of it:
three probes, requests/limits, topology spread, ServiceAccount, and
`securityContext` with `runAsNonRoot`, `seccompProfile`, `capabilities:
drop: [ALL]`. `kubernetes/scheduling/hpa.yaml` + `pdb.yaml` are add-on layers
applied in module 04. `scripts/setup-metrics-server.sh` is the one thing the
cluster doesn't come with.

At a company, platform teams enforce this with Pod Security Standards or OPA/Gatekeeper —
deny deployments without probes/limits/securityContext before they ever reach
the API admits them. CI checks Helm and Kustomize rendering. Module 11
shows how to enforce admission rules in the cluster.

## Vocabulary

- **Probe** — health check executed by the kubelet against a container.
- **Startup probe** — extra time for slow starts before liveness/readiness run.
- **Readiness** — "am I in the Service?" **Liveness** — "should I be restarted?"
- **Request** — guaranteed share (scheduling + QoS). **Limit** — hard ceiling.
- **QoS class** — Guaranteed/Burstable/BestEffort, derived from
  requests/limits; controls eviction order.
- **OOMKilled** — cgroup memory limit exceeded; container exit reason 137.
- **HPA** — autoscales replicas from CPU/custom metrics; needs Metrics API.
- **VPA** — adjusts requests/limits vertically (not used here).
- **PDB** — availability floor for *voluntary* evictions (drain, upgrade).
- **Cordon** — mark node unschedulable. **Drain** — evict its pods gracefully.
- **Topology spread** — placement rule to split replicas across nodes/zones.
- **RBAC** — Role (verbs on resources) bound to a ServiceAccount or user.
- **securityContext** — per-pod/per-container drop of capabilities, non-root,
  seccomp.
- **ServiceAccount** — the in-cluster identity a pod uses to call the API.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
