# 09 — AI inference: troubleshooting

## Case 1 — `make ai-up` fails at "kind load docker-image"

**Diagnostic path**

```bash
docker images | grep incident-inference
kind get clusters
kind load docker-image incident-inference:1.0.0 --name lab
```

**Root cause.** The kind cluster `lab` doesn't exist or has been recreated since
the image was built. `build-images.sh` only loads if `kind get clusters` lists
`lab` — recreating the cluster destroys node-side image caches. Re-run
`make ai-up` after `make cluster-multi`.

## Case 2 — inference pod stuck `Pending` with `0/3 nodes are available`

**Diagnostic path**

```bash
kubectl -n app describe pod -l app=inference | grep -A20 Events
kubectl -n app describe pod -l app=inference | grep -E 'Requests|Limits'
kubectl get nodes -o jsonpath='{.items[*].status.allocatable.memory}{"\n"}'
kubectl -n app delete pod -l app=inference && kubectl -n app apply -f ai-platform/deployment.yaml
```

**Root cause.** The model asks `requests.memory: 1Gi`, `limits.memory: 2Gi`;
kind's workers are on a 6GB colima VM that's already carrying the rest of the
stack. `Pending` with "Insufficient memory" is the scheduler honestly saying
this VM can't fit it. Kill other workloads (e.g., `helm uninstall monitoring`,
delete old Deployments) or use the single-node cluster.

## Case 3 — Model file checksum failed at ai-up

**Diagnostic path**

```bash
shasum -a 256 models/qwen2.5-0.5b-q4_k_m.gguf
ls -la models/
rm models/qwen2.5-0.5b-q4_k_m.gguf
python3 ai-platform/download-model.py
```

**Root cause.** Corrupted/partial download (network interruption) or wrong file.
`download-model.py` prints the expected SHA256 first; a mismatch lines up
exactly with what you compute. Deleting and re-running fixes 100% of these.

## Case 4 — inference pod starts but stays `0/1 Ready` forever

**Diagnostic path**

```bash
kubectl -n app logs -l app=inference --tail=20
kubectl -n app describe pod -l app=inference | grep -A15 Probe
kubectl -n app exec -l app=inference -- wget -qO- http://127.0.0.1:8080/health 2>&1
```

**Root cause.** Model load hangs or crashed (OOM) before `/health` bound. The
startupProbe's 60-failure × 5s window sounds generous but a 491MB load into
cgroup-limited RAM can OOM silently. Check `kubectl -n app describe pod | grep
OOMKilled`, look at `kubectl top pod`, and validate the model file size.

## Case 5 — /incidents/{id}/summary returns 503 with "inference disabled by LAB_INFERENCE_FAIL"

**Diagnostic path**

```bash
kubectl -n app get deploy/api -o jsonpath='{.spec.template.spec.containers[0].env}'
kubectl -n app get pods -l app=inference
kubectl -n app logs deploy/api --tail=10
```

**Root cause.** The API has the lab fault flag set: `LAB_INFERENCE_FAIL=1` in
`api-platform/...` or the deployment. Normal operation requires it absent or 0;
check the ConfigMap and any inherited env vars.

## Case 6 — Summary route is slow, not failing, but too slow

**Diagnostic path**

```bash
kubectl -n app logs -l app=inference --tail=5
kubectl -n app top pod -l app=inference
kubectl -n app exec deploy/inference -- wget -qO- http://127.0.0.1:8080/metrics
kubectl -n app get events --sort-by=.lastTimestamp | grep inference | tail
```

**Root cause.** The pod is throttled (CPU limit too low) or OOMing constantly
and restarting (look at `Last State: Terminated` or restarts counter). Even
healthy, 2 cores × 4 threads with a 0.5B model on this VM is in the
~15 tok/s range; if it feels slower than that — that's the real TTFT hitting
the wall, not the app.

## Case 7 — `/v1/chat/completions` returns invalid JSON or half an answer

**Diagnostic path**

```bash
kubectl -n app logs deploy/inference --tail=15
kubectl -n app exec deploy/api -- python -c "import os; print(os.environ['INFERENCE_URL'])"
kubectl -n app log deploy/api | grep -E 'llm_requests|error'
```

**Root cause.** Usually a truncated generation — `max_tokens` too low on the
client side, or the KV cache overflowed the context window. The lab sets a
2048-token context at the server; prompts beyond that get truncated. Check the
request's `max_tokens` against what the server actually allows.

## Case 8 — GPU cluster: pod scheduled but nvidia.com/gpu shows 0

**Diagnostic path**

```bash
kubectl get nodes -o jsonpath='{.items[*].status.capacity}{"\n"}' | grep -o 'nvidia.com/gpu'
kubectl -n app describe pod inference | grep -E 'Requests|Limits'
kubectl -n kube-system get pods -l app=nvidia-device-plugin-daemonset
```

**Root cause.** The device plugin isn't installed or the pod requested CPU/memory
but not the GPU. On a colima-only cluster this is a known lab constraint (no
GPU on the local VM) — the answer is scheduling theory, not broken pods.
