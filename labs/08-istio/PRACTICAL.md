# 08 — Istio: practical lab

[Course](../README.md) / [08 · Istio](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereq: `make deploy` healthy; colima has headroom (Istio adds ~1 CPU/1Gi).

## 1. Install Istio and expose the gateway

```bash
make istio-up
```

```text
~✔ Istio core installed ... Ingress gateways installed
~deployment "istiod" successfully rolled out
~==> Istio installed. Gateway: http://localhost (NodePort 30080)
```

**Predict:** why does `curl http://localhost` work at all — what did
`scripts/istio-setup.sh` patch onto `svc/istio-ingressgateway`? (The NodePort
30080 patch; kind's `extraPortMappings` forwards host `:80` → container
`:30080`.)

## 2. Baseline: two versions behind a gateway

```bash
make istio-baseline
```

```text
~deployment "api-v1" successfully rolled out
~deployment "api-v2" successfully rolled out
~==> baseline ready: curl -s http://localhost/version
```

```bash
kubectl -n app get pods -l app=api
kubectl -n app get pod -l version=v1 -o jsonpath='{.items[0].spec.containers[*].name}{"\n"}'
```

```text
~api  istio-proxy
```

Every pod in ns `app` now has an Envoy sidecar. Read the three CRDs — no
guessing:

```bash
kubectl -n app get gateway,virtualservice,destinationrule
kubectl -n app get virtualservice api -o yaml | grep -A12 'route:'
curl -s http://localhost/version
```

```text
~{"app":"incident-api","version":"1.0.0","commit":"dev"}
```

100% v1 — the baseline `virtual-service.yaml` sends weight 100 → subset v1.

## 3. Progressive delivery with real numbers

```bash
make canary-test
```

```text
~   1.0.0:  200 (100%)
```

**Predict:** after `make canary-90-10` runs `canary.yaml` (90/10), what does
200 requests *statistically* look like — exactly 180/20?

```bash
make canary-90-10
make canary-test
```

```text
~   1.0.0:  178 (89%)
~   2.0.0:   22 (11%)
```

Sampling error is real: 200 draws of a p=0.1 split land ±2% typically. Now the
50/50 step: edit `istio/traffic-management/canary.yaml` to `weight: 50 /
weight: 50`, apply, re-run `make canary-test`. Then 0/100 the same way.
Finally reset:

```bash
make istio-reset
curl -s http://localhost/version
```

## 4. Timeout and fault injection

```bash
kubectl apply -f istio/traffic-management/timeout.yaml
```

**Predict:** the lab app's `/healthz` is fast — which endpoint would a 2s
proxy-side timeout actually affect? (Then read what the timeout file routes:
all traffic, subset v1.)

```bash
kubectl apply -f istio/traffic-management/fault-injection.yaml
for i in $(seq 1 10); do curl -s -o /dev/null -w '%{http_code} ' http://localhost/version; done; echo
```

```text
~503 200 503 200 503 503 200 200 503 200
```

~50% of responses are 503 — never touching the app code. Restore with
`make istio-reset`.

## 5. mTLS STRICT + authorization policy

```bash
make mtls-strict
kubectl -n app get peerauthentication,authorizationpolicy
```

**Predict:** a pod *without* a sidecar in the same namespace — can it still
curl the api once STRICT is on? Test:

```bash
kubectl -n app run plain --rm -i --image=curlimages/curl --restart=Never \
  --overrides='{"metadata":{"annotations":{"sidecar.istio.io/inject":"false"}}}' -- \
  curl -sS -m 3 http://api/readyz; echo "exit=$?"
```

```text
~curl: (56) Recv failure: Connection reset by peer
~exit=56
```

STRICT mTLS rejects the plaintext handshake before any request exists. Through
the gateway (whose Envoy has valid certs and is allowlisted by
`authorization-policy.yaml`) it still works:

```bash
curl -s http://localhost/version
```

```text
~{"app":"incident-api","version":"1.0.0","commit":"dev"}
```

```bash
make mtls-off
```

## Done when

- [ ] The distribution table printed ~real percentages for 100/0, 90/10, 50/50, 0/100.
- [ ] You read every VirtualService you applied — not just applied it.
- [ ] The plaintext pod was rejected under STRICT while the gateway still served.
- [ ] You can draw the Gateway→VirtualService→DestinationRule chain from memory.

## At work this week

Write the VirtualService diff your current release process *wishes* it had:
one file, weights for v1/v2, rolled forward in steps by editing one number.
Even without a mesh at work yet, the diff is the argument for getting one.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 09 · AI inference →](../09-ai-inference/README.md)**
