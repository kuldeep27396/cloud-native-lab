# 09 — AI inference: interview questions

**Q: What actually determines how long a Kubernetes-based LLM takes to answer?**
Prefill speed (prompt processing, parallel), decode speed (per-token, serial),
TTFT (await first token), plus queueing if more requests arrive than the server
can interleave. None of these are "it's slow because it's AI" — each is a
specific pipeline stage with a specific bottleneck.

Follow-ups: which stage does a small batch of short prompts favor?

**Q: TTFT vs. tokens/s vs. overall latency — which matters for an SLO?**
TTFT is perceived responsiveness ("did it start"); tokens/s is throughput for
one request; end-to-end is what the API user measures. A strict SLO usually
places separate targets: p95 TTFT < 1s, p95 tokens/s sustained > N. The repo's
`benchmark.py` reports TTFT + tok/s precisely so you can answer this.

Follow-ups: which one degrades first under CPU contention?

**Q: What does quantization Q4_K_M trade off?**
~4-bit weights ≈ 1/4 the size of FP16 and 2–4× faster memory-bound CPU decode,
at a measurable quality drop. For a 0.5B parameter model on 2 CPU cores, it's
more like a necessity than a choice — you can't afford full precision anyway.

Follow-ups: why is 2 threads the sweet spot for this kind of model on a laptop?

**Q: Why does inference deployment use `strategy: Recreate`, not rolling?**
Because starting a new pod *before* the old one drains double-books the RAM
(and on a 6GB colima VM that's fatal). The Deployment only switches once the
old pod exits, keeping peak memory = 1 model copy. The tradeoff is a genuine
downtime window, which the startupProbe shields by keeping the new pod out of
rotation until it can serve.

Follow-ups: how does KServe or vLLM solve this differently?

**Q: How do you observe an LLM service in Kubernetes?**
Application metrics (`llm_requests_total{result}`) on the standard
Prometheus/Grafana, plus a dedicated Grafana dashboard for TTFT and tok/s.
`observability/prometheus/alert-rules.yaml` has `InferenceUnavailable` for the
silo that breaks: count errors over a minute and page on that.

Follow-ups: which label cardinality would you add to 'result=error' that you
would never add to http_requests_total?

**Q: Batch inference vs synchronous "one prompt one reply" — costs?**
Single-request is what the tiny llama.cpp server here does: simple, deterministic,
but wasteful on GPU. Continuous batching (vLLM) overlaps decode steps between
in-flight requests, trading a bit of latency for 10×+ GPU utilization. This
tradeoff is the entire reason enterprise serving platforms exist.

Follow-ups: which component in the chain owns the batching?

**Q: What changes on Kubernetes when you go from CPU to GPU?**
Node pools get a GPU tag, requests/limits include `nvidia.com/gpu: 1`, and the
inference pod runs CUDA containers. Prometheus must scrape GPU metrics too
(device plugin, DCGM exporter). The manifest surface area grows but the pod
shape is the same — which is why labs like this one stay CPU-cheap.

Follow-ups: which part of the stack installs the device plugin?

**Q: Load a model into GPU memory inside a pod. Where does that memory come from?**
GPU memory is separate from pod memory limits; the pod's `memory` request covers
host-side caches and page maps. You can't `kubectl top` a GPU; you need DCGM or
the driver's metrics. The pod's `limits.memory: 2Gi` is about RSS, not VRAM.

Follow-ups: what metric tells you the model exceeded VRAM before OOM?

**Q: Why KServe and not just more Deployments for models?**
KServe standardizes model-specific concerns: InferenceService CRD, autoscaling
on GPU metrics and request rate, scaling-to-zero for expensive-models-idle-most-of-the-time,
and multi-model sharing of a GPU. Deployments work; KServe avoids writing the
same "model-aware" scaffolding for every model.

Follow-ups: what does KServe's scale-to-zero need that Deployments don't?

**Q: What does `LLM_TIMEOUT_SECONDS` protect, and why 10s in this lab?**
It protects the API handler from waiting forever on a degraded inference
backend. It must be longer than p99 TTFT + p99 full-decode, or you're failing
valid requests, and short enough to keep busy-waiting clients reasonable. 10s
covers the 0.5B model while a 2-core pod warms up.

Follow-ups: what's the right relationship between this timeout and the
VirtualService timeout from module 08?

**Q: What's the failure-mode map of "LLM feature in the app"?**
1. Cold start (startupProbe budget), 2. degenerate output (model quality —
quality checks needed upstream), 3. timeouts (`LLM_TIMEOUT_SECONDS`), 4.
errors (`llm_requests_total{result="error"}` → alert), 5. OOM during load
(limits), 6. autoscaling chaos from CPU-based HPA on a memory-bound workload.

Follow-ups: which of these is invisible in `http_requests_total`?

**Q: How do you explain "GPU is idle but inference is slow" to a PM?**
The bottleneck is memory bandwidth per token, not FLOPs. The GPU reads ~491MB
of weights per token it generates; that's why adding more threads) doesn't make
it faster. More FLOPs (batching, MoE) don't change the memory-bound frontier
of decode.

Follow-ups: what would quantization *not* fix about this bottleneck?
