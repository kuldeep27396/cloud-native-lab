# 08 — Istio: service mesh, canary releases, mTLS

[Course](../README.md) / [08 · Istio](README.md) / **1 of 3 · Theory**

## The problem this solves

Every team ends up writing the same networking logic *into* their app: retries
with backoff, timeouts, per-version traffic splitting for gradual rollouts,
mTLS between services, "who is allowed to call whom." Ten services in five
languages means ten inconsistent implementations, and your canary is a bash loop
hitting both URLs.

A **service mesh** moves that concern to the infrastructure: a proxy sits next
to each pod, and a control plane programs all of them. Traffic split, timeout,
fault injection, and encryption become YAML, identical for every service,
visible in one place.

## How it works internally

**Data plane.** Each workload pod gets an **Envoy sidecar** (injection via the
`istio-injection=enabled` namespace label). All pod traffic flows through its
Envoy — the app talks to "localhost," Envoy talks to the world.

**Control plane.** `istiod` watches the Kubernetes API and your Istio CRDs and
pushes generated Envoy config to every sidecar via xDS. You edit a
VirtualService; a few seconds later every proxy routes differently. No pod
restarts.

**The three CRDs that matter here:**

- **Gateway** — exposes a port on the shared ingress gateway
  (`istio-ingressgateway`), patched to NodePort `30080` so kind's host-port
  mapping makes it `http://localhost`.
- **VirtualService** — routing: which host, which subset of the Service, with
  what weight, timeout, or fault rule.
- **DestinationRule** — what a "subset" is (label selector, here
  `version: v1|v2`) plus connection/load-balancing policy and outlier
  detection.

```
  curl http://localhost/version
        │
  kind  :80 ──► NodePort 30080 ──► istio-ingressgateway (Envoy)
                                        │
                          VirtualService api (weights v1/v2)
                                        │
              ┌───────────────────────┴───────────────┐
              ▼                                       ▼
     DestinationRule subset v1          DestinationRule subset v2
     (pods version=v1, sidecar)         (pods version=v2, sidecar)
```

**Ambient vs sidecars.** Sidecar mode (what this repo uses, `profile=default`)
puts one proxy per pod — simple, well understood, costs ~50–100MB RSS per pod.
Ambient mode removes per-pod proxies in favor of a per-node ztunnel + optional
waypoint proxies — newer, fewer moving parts per pod, but fewer enterprise
miles. Learn sidecars first; you'll recognize what ambient changes.

## How this maps to the repo and to a platform team

`make istio-up` installs istiod + the ingress gateway and patches the gateway
to NodePort 30080 (so `curl http://localhost` works on kind). `make
istio-baseline` enables injection in ns `app`, deploys `api-v1` (weight 100)
and `api-v2` (weight 0), and installs Gateway/VirtualService/DestinationRule.
From there it's pure traffic shaping: `make canary-90-10`, `make canary-test`,
timeout + fault-injection demos, and `make mtls-strict` / `mtls-off`.

At a company, the platform team owns the mesh install/version/upgrades, the
gateway topology, and the peer-authentication default. App teams own their
VirtualServices/DestinationRules. The common enterprise story: mTLS everywhere
because compliance asked, canary releases because incidents taught.

## Vocabulary

- **Service mesh** — infrastructure layer that owns service-to-service traffic.
- **Sidecar** — an Envoy proxy container injected into every pod.
- **Data plane vs control plane** — proxies moving packets vs istiod deciding
  what they should do.
- **Ingress gateway** — dedicated Envoy Deployment at the cluster edge.
- **VirtualService** — routing rules (weights, match, timeout, fault).
- **DestinationRule** — subsets (label-selected pod groups) + connection policy.
- **Subset** — a named subset of a Service's pods, like `v1`/`v2` by label.
- **Canary / progressive delivery** — shifting traffic between versions in
  steps (100/0 → 90/10 → 50/50 → 0/100).
- **Outlier detection** — eject a pod after consecutive errors (circuit breaker).
- **PeerAuthentication** — mTLS mode for a workload (STRICT requires mesh auth).
- **AuthorizationPolicy** — who may talk to a workload (source identity/ns).
- **Ambient mesh** — sidecar-less mode: ztunnel per node, waypoint per service.
- **Weighted HTTP routing** — weights give the expected share of requests
  routed to each destination. Small samples can differ from the configured split.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
