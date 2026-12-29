# 02 — Kubernetes core: pods, controllers, the control loop

[Course](../README.md) / [02 · Kubernetes core](README.md) / **1 of 3 · Theory**

## The problem this solves

`docker run` manages one container on one host. It cannot answer: restart it
when it dies, keep exactly 4 copies alive across 20 machines, replace an
already-running copy with a new version without dropping traffic, or recover
when a whole host vanishes. Before Kubernetes, teams wrote init scripts,
health-check cron jobs, and bespoke deploy tooling to fake these properties —
and every company's version failed differently.

Kubernetes turns "the state I want" into a database row ("2 pods labeled
`app=api`, spread across nodes") and runs **controllers** that endlessly converge
reality toward it. You describe the desired state once; the system heals,
schedules, and rolls forward without you.

## How it works internally

The API server is the only front door: every `kubectl` call and every internal
component talks to it. State lives in **etcd** (a consistent key-value store).
Everything else is a control loop: watch the API, compare desired vs actual,
act.

```
                      ┌──────────────────┐
   kubectl apply ───► │   API server     │ ◄────── kubelet (per node)
                      └────┬───┬───┬─────┘
                           │   │   │
                        ┌──▼─┐ │ ┌─▼───────────┐
                        │etcd│ │ │ controllers │ Deployment, ReplicaSet,
                        └────┘ │ │  managers   │ StatefulSet, endpoints…
                               │ └─┬───────────┘
                               │   │ watch + act
                               │ ┌─▼───────────┐
                               │ │  scheduler  │ picks a node per pending pod
                               │ └─────────────┘
```

Key object chain for a stateless app:

- **Pod** — the smallest schedulable unit; one or more containers sharing net +
  storage. Disposable by design.
- **ReplicaSet** — keeps N identical pods alive; replaces failures. You never
  touch it directly.
- **Deployment** — owns ReplicaSets and adds rollout strategy (surge, max
  unavailable), history, and rollback. This is what you manage.
- **Service** — a stable virtual IP + DNS name over the *dynamic* set of pods a
  selector matches. Pods come and go; the Service IP and `api.app.svc.cluster.local`
  do not.

`kubernetes/fundamentals/deployment.yaml` in this repo is a real Deployment:
2 replicas, `serviceAccountName: api`, three probes, topology spread across
nodes, non-root. `service.yaml` fronts it so a pod restart doesn't change the
address you curl.

## How this maps to the repo and to a platform team

The repo's core stack is the minimal real thing: a namespace, a ConfigMap
(with a Secret example), the api Deployment, its Service, a Postgres
StatefulSet for state, and a `Job` that initializes the database once. It's
everything a small service actually needs, worded plainly. `make deploy` =
`scripts/deploy-core.sh` = apply + rollout wait, which is the shape of every
CD pipeline you've ever seen.

At a company, the platform team owns the cluster (nodes, networking, CNI,
etcd backups, upgrades), the shared controllers you don't write (Ingress,
cert-manager, policy engines), and the paved-road templates app teams copy.
You as the app-team backend owner write the Deployment/Service and trust the
platform's controllers to keep it alive.

## Vocabulary

- **Pod** — smallest deployable unit; scheduled on one node; ephemeral IP.
- **Deployment** — declarative rolling updates + replica count over ReplicaSets.
- **ReplicaSet** — maintains N pod replicas; owned by a Deployment.
- **Service** — stable virtual IP/DNS over a label-selected set of pods.
- **Selector** — label query (`app=api`) linking a Service or Deployment to pods.
- **Namespace** — tenancy/scope boundary; also where RBAC and quotas apply.
- **Control plane** — apiserver + etcd + scheduler + controller-manager.
- **Desired vs observed state** — what you asked for vs what reconcile reports.
- **Rollout** — Deployment's replacement of old pods with new pods in waves.
- **EndpointSlice** — the per-Service list of ready pod IPs the proxy routes to.
- **ConfigMap / Secret** — config and sensitive values, injected as env/files.
- **Probe** — periodic health check (startup, readiness, liveness).
- **Reconcile** — a controller's "make reality match spec" act.
- **etcd** — the strongly-consistent store holding all cluster state.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
