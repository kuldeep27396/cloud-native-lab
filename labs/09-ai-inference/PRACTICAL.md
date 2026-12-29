# 09 — AI inference: practical lab

[Course](../README.md) / [09 · AI inference](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereq: `make deploy` healthy; model file will be downloaded on first `make ai-up`.

## 1. Download + verify the model (SHA256-verified)

```bash
make ai-up
```

```text
~downloading https://huggingface.co/... (491 MB) ...
~verified: /Users/…/cloud-native-lab/models/qwen2.5-0.5b-q4_k_m.gguf (491 MB)
~==> inference ready. Test from a pod:
```

`scripts/ai-setup.sh` loads the model, builds the inference image, injects it
into kind's nodes, and rolls out the Deployment.

## 2. Wire the API to the inference service

The raw manifests give the api a default `localhost:8090` inference URL. Point
it at the in-cluster service:

```bash
kubectl -n app set env deploy/api INFERENCE_URL=http://inference:8080/v1
kubectl -n app rollout status deploy/api
kubectl -n app get svc inference
```

```text
~NAME        TYPE        CLUSTER-IP   EXTERNAL-IP   PORT(S)
~inference   ClusterIP   10.96.x.x    <none>        8080/TCP
```

**Predict:** why does `deployment.yaml` use `strategy: Recreate` instead of a
RollingUpdate? (Model load is memory-heavy; you don't want two pods at double
RAM during a rollout on a 6GB VM.)

## 3. Cold start + port-forward the server directly

```bash
kubectl -n app logs deploy/inference --tail=5
kubectl -n app describe pod -l app=inference | grep -A10 'Conditions'
kubectl -n app port-forward svc/inference 8090:8080 &
```

```text
~startup probe succeeded after ~35s
~Conditions: Ready=True
~Forwarding from 127.0.0.1:8090 -> 8080
```

**Predict:** what's taking the time — the docker image pull (+ kind load you're
skipping) or the model load into RAM? For a 491MB quantized model on CPU2, the
model load dominates; the startupProbe's 60-failure budget is there for it.

## 4. Direct benchmark numbers

```bash
uv run python ai-platform/benchmark.py http://localhost:8090/v1
```

```text
~run 1: ttft=0.85s total=3.2s chunks=60 tok/s=18.8
~run 2: ttft=0.82s total=3.1s chunks=60 tok/s=19.2
~run 3: ttft=0.88s total=3.4s chunks=60 tok/s=17.9
```

Expect ~15–25 tok/s on 2 Apple-Silicon cores. Write your own actual numbers
down — they're your baseline for understanding where TTFT lands.

## 5. Use it through the API (what users see)

```bash
curl -s -X POST http://localhost:8080/incidents \
  -H 'content-type: application/json' \
  -d '{"title":"DB latency spike after 02:14 deploy"}' | grep -o '"id":[0-9]*'
```

**Predict:** this returns an incident ID. Now call the LLM route — how long
until you get a summary? (First request is TTFT-bound plus decode; the
subsequent ones reuse the warm KV cache.)

```bash
ID=<id-from-above>
curl -s http://localhost:8080/incidents/$ID/summary -X POST | head -3
```

## 6. Evaluation and "what breaks when inference is down"

```bash
uv run python ai-platform/evaluation.py http://localhost:8080
kubectl -n app scale deploy/inference --replicas=0
curl -s -o /dev/null -w '%{http_code}\n' -X POST http://localhost:8080/incidents/$ID/summary
```

```text
~503
```

**Predict:** why does the API stay healthy on `/readyz` and only the summary
route 5xx? The mesh/platform protects the wrong thing — the api doesn't take
the inference pod's health as a liveness dependency (correctly).

Restore:

```bash
kubectl -n app scale deploy/inference --replicas=1
kubectl -n app rollout status deploy/inference
```

## Done when

- [ ] Model SHA-verified through `download-model.py`, not just downloaded.
- [ ] You can articulate TTFT vs tokens/s from the benchmark output.
- [ ] `evaluation.py` passed all 3 incidents.
- [ ] You scaled inference to 0 and watched the summary route return 503 while
      `/readyz` stayed green.

## At work this week

Write down the TTFT and tokens/s of your team's actual inference service
(the endpoint behind whatever your incident tool uses). Ask the platform team
why it's not already on an autoscaler or a speculative-decode setup — the
answer will tell you more about your org's GPU maturity than the architecture
diagram.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 10 · Incident response →](../10-capstone/README.md)**
