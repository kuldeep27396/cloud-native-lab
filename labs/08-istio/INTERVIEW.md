# 08 — Istio: interview questions

**Q: What problem does a service mesh solve that doesn't already exist?**
Centralized traffic control (routing, splitting), observability out of the box,
and consistent security (mTLS, authz) without application code changes. The
"already exists" answer is usually "a mix of library + ingress controller +
config per app" — the mesh standardizes it into a platform.

Follow-ups: what percentage of your org's apps would actually use its features?

**Q: Sidecar vs ambient — the real tradeoff?**
Sidecar: one proxy per pod — clear ownership, better isolation, more memory
(~50–100MB per pod), and a restart of every workload at install. Ambient: a
shared ztunnel per node with optional waypoint proxies — no per-pod cost, but
you lose per-pod policy granularity and inherit newer operational risk.

Follow-ups: what would you check before recommending ambient to your platform
team?

**Q: What's the difference between Gateway, VirtualService, and DestinationRule?**
Gateway exposes ports/protocols at the ingress tier (what the outside world
sees). VirtualService defines the routing decision for a given host ("90/10
v1/v2"). DestinationRule defines subsets (labels → pod groups) and connection
policy. Gateways point at VirtualServices; VirtualServices point at subsets.

Follow-ups: which of these would you change to add a header-match rule?

**Q: What does the percentages on canary-test.sh actually measure?**
`curl http://localhost/version` hits the istio-ingressgateway, which routes
per the VirtualService weights to v1/v2. `scripts/canary-test.sh` tallies N
samples and divides — random split, so 90/10 will rarely be exactly 180/20 in
200 samples. `binomial(n,p)` explains the noise.

Follow-ups: given n=200 and expected p=0.1, what 95% interval does the sample
typically fall in?

**Q: What is mTLS STRICT without an AuthorizationPolicy?**
STRICT rejects plaintext connections at handshake time (before the request
exists). An AuthorizationPolicy then decides *who among valid mesh identities*
may proceed. In the lab, a plain pod is dropped at TLS; the gateway is allowed
because it's a valid identity in `istio-system`.

Follow-ups: what's the risk of AuthorizationPolicy without STRICT?

**Q: Why is a Service mesh's timeout different from the app's?**
Istio's `VirtualService.timeout` is a *proxy-side* ceiling: it returns 504 to
the caller after N seconds regardless of what the app is doing. An in-app
timeout can retry or abort cleanly; the mesh timeout is a blunt ceiling for
"this connection is taking too long" that ignores graceful behavior.

Follow-ups: which timeout should be longer, and how would you prove it?

**Q: Outlier detection vs fault injection — which one is chaos and which is
resilience?**
Fault injection deliberately breaks requests (50% 503 in the lab) to test
resilience. Outlier detection *removes* misbehaving backends from the rotation
(consecutive5xxErrors: 3 in this repo) so callers don't keep hammering a sick
pod.

Follow-ups: which DestinationRule field would you tune for a slow-but-not-dead
backend?

**Q: What happens to the raw `deploy/api` when you enable sidecar injection on
the namespace?**
The namespace is labeled `istio-injection=enabled`, and from that point every
new Pod gets an Envoy container. Existing pods (the module-02 `api`) don't
restart; they'd need `kubectl rollout restart` to join the mesh.

Follow-ups: what's the correct sequence for a mesh enablement rollout?

**Q: How would your platform team roll out Istio safely?**
Install the control plane without touching namespaces, enable injection per
namespace (starting with internal ones), keep `mtls` permissive until
everything joins, then namespace-by-namespace flip to STRICT. `istio-up` +
`istio-baseline` in this repo is exactly that sequence.

Follow-ups: which make target in this repo models each step?

**Q: What does the ingress gateway on NodePort 30080 stand in for at a
company?**
A cloud LoadBalancer (ELB/GCP L7) targeting the same gateway. The lab's kind
`extraPortMappings + NodePort 30080` pattern maps 1:1 — your browser hits
:80, the gateway accepts, routes per Gateway+VirtualService, and forwards
to the destination service.

Follow-ups: which of the repo's CRDs is the cloud-LoadBalancer-equivalent
knob?

**Q: What's the risk of "canary" via `kubectl scale`?**
Scaling doesn't split traffic — it splits *replicas*. The load balancer
spreads evenly, so a 2-v1 + 1-v2 replica split is 33/66 traffic split, not
the 90/10 you set in the manifest. Weights on the VirtualService are
exactly that: connection weights, not pod counts.

Follow-ups: what's the difference between "weight" and "percentage of pods"?

**Q: What's the hardest thing to debug about a mesh?**
The extra hop: a request goes client → its sidecar → the remote sidecar → the
app. Each hop can add a timeout, fault, or mTLS block. The discipline is to
aim the debug at the *proxy* first (`kubectl logs <pod> -c istio-proxy`),
then the app.

Follow-ups: which command is in your runbook for "did Istio's sidecar get
injected at all?"
