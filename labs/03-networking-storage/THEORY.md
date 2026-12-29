# 03 — Networking & storage: Services, DNS, Ingress, StatefulSets

[Course](../README.md) / [03 · Networking and storage](README.md) / **1 of 3 · Theory**

## The problem this solves

Pods get random IPs, die, and move between nodes — but two pods still need to
find each other, and the database still needs its files after a restart. Before
Kubernetes networking, teams ran static registries (Consul, ZooKeeper, text
files) that were always stale, and volume management meant host mounts that
broke the moment a pod was rescheduled elsewhere.

Kubernetes splits the problem cleanly: **Services + DNS** give you a stable
identity over an unstable set of pods, **Ingress / Gateway API** shape the one
front door into the cluster, and **PersistentVolumes + StatefulSets** give
stateful workloads storage and identity that outlive any pod.

## How it works internally

**Services.** A Service is a virtual IP allocated at creation, plus an
EndpointSlice object that tracks which pods currently match the selector *and*
are Ready. kube-proxy (or the CNI's eBPF dataplane) programs node iptables/nftables
rules that DNAT traffic for the Service IP to one of the ready endpoints.
The Service IP never changes even when every backend pod is replaced.

**DNS.** CoreDNS runs in the cluster and answers `service.namespace.svc.cluster.local`.
Inside a pod, `api` resolves because the pod's resolv.conf has
`search app.svc.cluster.local svc.cluster.local cluster.local` — a short name
expands to the pod's own namespace first.

**Ingress → Gateway API.** Ingress objects describe HTTP routing (host/path →
Service) but the actual load balancer comes from a controller
(ingress-nginx, Traefik, or a cloud LB). The original ingress-nginx controller
was retired in March 2026; the community direction is the Gateway API
(`Gateway`, `HTTPRoute`), which is richer, typed, and role-separated. This repo
moves to Gateway-style routing implicitly in module 08 (Istio Gateway +
VirtualService are the mesh-native equivalents).

**Storage.** A PersistentVolumeClaim asks for "1Gi, ReadWriteOnce"; a
provisioner (kind ships `standard`) binds a real Volume. A **StatefulSet** adds
ordered, stable identity (`postgres-0`, stable DNS `postgres-0.postgres`) and
**volumeClaimTemplates** give each replica its own PVC, named
`data-postgres-0`. Delete the pod; the PVC stays; the same PVC is reattached
when `postgres-0` comes back.

```
 Ingress/Gateway (istio-ingressgateway, NodePort 30080 → localhost:80)
          │
   Service api (ClusterIP 10.96.0.42)      Service postgres (headless)
          │                                        │
   EndpointSlice [10.244.1.7, 10.244.2.12]   postgres-0 + PVC data-postgres-0
          │                                        │
   kube-proxy DNAT → pod IP              PV (kind local-path)
                                               │
                                           hostPath dir on node
```

## How this maps to the repo and to a platform team

In the repo: `kubernetes/fundamentals/service.yaml` fronts the api; module 02's
`kubectl -n app get endpoints api` shows the live membership; the
`postgres-statefulset.yaml` + headless Service (`clusterIP: None`) is the exact
shape production Postgres-on-Kubernetes takes; and
`kubernetes/security/network-policy.yaml` whitelists api↔postgres traffic. The
lab's network entry point is kind's `extraPortMappings` (container 30080 →
host 80), which module 08 reuses for Istio's gateway.

At a company, the platform team owns CNI choice (Calico/Cilium), Ingress/Gateway
controllers, cert lifecycle, and the storage classes. App teams write Services,
NetworkPolicies, and PVCs into the namespaces given to them.

## Vocabulary

- **ClusterIP** — internal-only virtual IP for east-west traffic; the default.
- **NodePort** — exposes the Service on a fixed port on every node's IP; how the
  lab's gateway reaches the host (`30080`).
- **Headless Service** — `clusterIP: None`; DNS returns pod IPs directly,
  needed by StatefulSets.
- **EndpointSlice** — shardable list of ready backends behind a Service.
- **Ingress** (legacy) — HTTP routing object; needs a controller to do anything.
- **Gateway API** — the typed successor: Gateway + HTTPRoute, role-separated.
- **NetworkPolicy** — L3/L4 allowlist enforced by the CNI; default is
  allow-all until a policy selects the pod.
- **PersistentVolume (PV)** — cluster-level storage resource.
- **PersistentVolumeClaim (PVC)** — a workload's binding request for storage.
- **StorageClass** — provisioner template (`standard` on kind = local-path).
- **StatefulSet** — Deployment for stateful workloads: ordered names, stable
  network identity, per-pod PVCs.
- **volumeClaimTemplate** — PVC blueprint stamped per replica (`data-postgres-0`).
- **CoreDNS** — in-cluster DNS server implementing `*.svc.cluster.local`.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
