# 08 — Istio: troubleshooting

## Case 1 — `make istio-up` didn't install the gateway

**Diagnostic path**

```bash
istioctl version
kubectl -n istio-system get pods
kubectl -n istio-system get svc istio-ingressgateway
```

**Root cause.** Istio install creates the control plane, but the ingress
gateway is a separate Helm chart in some profiles — check with
`kubectl -n istio-system get deploy`. `make istio-up` should include both
`istiod` and `istio-ingressgateway`; if only istiod, the gateway step failed.

## Case 2 — `curl http://localhost/version` connects but returns 503

**Diagnostic path**

```bash
kubectl -n istio-system logs deploy/istio-ingressgateway --tail=20
kubectl -n app get endpoints api-v1
kubectl -n app get virtualservice api -o jsonpath='{.spec.http}'
curl -s http://localhost/version
```

**Root cause.** The gateway pod is up but no route matched — usually the
VirtualService's `hosts`/`gateways` didn't match the Gateway's `servers`,
or the DestinationRule's `host` name is wrong. The `404` vs `503` distinction
tells you route-match-fail versus upstream-fail.

## Case 3 — `make canary-test` shows 100% v1 even though you applied 90/10

**Diagnostic path**

```bash
kubectl -n app get virtualservice api -o yaml | grep -B2 -A8 'weight'
kubectl -n app get pod -l app=api -o jsonpath='{.items[*].spec.containers[*].name}{"\n"}'
kubectl -n app get destinationrule api -o yaml | grep -A3 subset
curl -s http://localhost/version | head -3
```

**Root cause.** `virtual-service.yaml` from `istio-reset` (100/0) was applied
after the canary overlay, or the VirtualService name mismatches between the
two (each `kubectl apply -f istio/traffic-management/canary.yaml` replaces
the resource by name; 100/0 is in `istio/gateway/virtual-service.yaml`).
Confirm which was applied last — that's the current route.

## Case 4 — mTLS STRICT enabled and everything returns 503

**Diagnostic path**

```bash
kubectl -n app get peerauthentication api-strict -o yaml
kubectl -n app get authorizationpolicy api-policy -o yaml
kubectl -n app exec deploy/api-v1 -c istio-proxy -- curl -s http://api-v1/readyz
kubectl -n istio-system get svc istio-ingressgateway -o jsonpath='{.spec.type}{"\n"}'
```

**Root cause.** AuthorizationPolicy allows only sources from `istio-system` and
`app`: if the gateway Service is not part of `istio-system` (it is; NodePort
mapping is kind-only), or if the port field on the policy doesn't match, the
gateway itself gets blocked. Look at `kubectl -n istio-system logs
deploy/istio-ingressgateway --tail=5` for RBAC denials.

## Case 5 — Pod exists in ns `app` but has no sidecar

**Diagnostic path**

```bash
kubectl get ns app --show-labels
kubectl -n app get pod <pod> -o jsonpath='{.spec.containers[*].name}{"\n"}'
```

**Root cause.** The pod was created *before* `istio-injection=enabled` was
added to the namespace, or it was created with the annotation
`sidecar.istio.io/inject: "false"`. The only supported action is a
`kubectl -n app rollout restart` — no retroactive injection.

## Case 6 — Fault injection always returns 503, never 200

**Diagnostic path**

```bash
kubectl -n app get virtualservice api -o yaml | grep -B2 -A8 'fault'
kubectl -n app get pods -l version=v2
curl -s http://localhost/version | head -2
```

**Root cause.** `fault-injection.yaml` routes 100% to subset v2, which might
have zero ready pods (the version label didn't match, or the v2 deployment
never rolled out). The 50% 503 becomes 100% effectively. Restore with
`make istio-reset` and check the DestinationRule subsets exist.

## Case 7 — Timeout test not behaving as expected

**Diagnostic path**

```bash
kubectl -n app get virtualservice api -o jsonpath='{.spec.http[0].timeout}{"\n"}'
curl -s -w '\ntotal=%{time_total}\n' http://localhost/version -o /dev/null
kubectl -n app exec deploy/api-v1 -c istio-proxy -- tail -5 /dev/stdout 2>&1
```

**Root cause.** The VirtualService's timeout only applies to traffic that
*goes through* the gateway route — internal pod-to-pod traffic in `app` is
handled by sidecars, not the VirtualService's timeout. The 2s is measured
proxy-to-upstream, not user-to-service; also, the app's startupProbe might
make the pod unready before the timeout ever fires.

## Case 8 — `kubectl -n app edit virtualservice api` opens an empty editor

**Diagnostic path**

```bash
kubectl get vs -n app
kubectl get vs api -n app -o name
```

**Root cause.** `kubectl edit` on a CRD with a short name that doesn't exist —
Istio CRDs aren't aliased to `vs`/`dr`/`gw` everywhere; use full names or
explicit `virtualservices.networking.istio.io`.
