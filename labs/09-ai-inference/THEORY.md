# 09 — AI inference on Kubernetes: the SRE's mental model

[Course](../README.md) / [09 · AI inference](README.md) / **1 of 3 · Theory**

## The problem this solves

"Add an LLM summary feature to our incident tool" sounds like a product task.
To run it, someone has to answer: where do weights live, how much RAM does
loading them need, how long before a pod can serve, what degrades when it's
overloaded, and how do you observe that from the same dashboards as everything
else. That's not ML research — that's platform engineering on a new workload
class with different bottlenecks (memory-bound load, token-rate throughput,
cold starts measured in tens of seconds).

## How it works internally

**Weights + quantization.** A model is a file of floating-point weights.
Full precision (FP16) for a 0.5B model is ~1GB; quantizing to 4-bit
(`Q4_K_M`) drops it to **491 MB** at a small quality cost. Smaller weights =
less RAM, faster load, more tokens/s per core — the default tradeoff for CPU
serving.

**Prompt, tokens, KV cache.** A prompt is tokenized (≈0.75 words/token English).
Generation is one token per forward pass, and each pass reuses cached
attention state (the **KV cache**) instead of recomputing the whole prompt.
Two costs matter: time to process the prompt (*prefill*, parallel-friendly) and
time per generated token (*decode*, serial, memory-bandwidth-bound).

**The two latency numbers SREs watch:**

- **TTFT** (time to first token): prompt processing + first decode. User
  perception of "responsiveness."
- **tokens/s**: steady-state decode speed. Governs total request latency and
  how many concurrent requests one pod can serve.

**vLLM, llama.cpp, KServe.** This repo serves with
`ghcr.io/ggml-org/llama.cpp:server` — minimal, CPU-friendly GGuf runtime.
Production serving fleets usually run **vLLM** (GPU, continuous batching,
paged KV cache) behind autoscaling; **KServe** is the standard K8s control
plane for model servers (InferenceService CRDs, scale-to-zero, GPU support);
**GPU Operator** automates NVIDIA drivers/device plugins; **KEDA** scales on
queue depth/GPU metrics because CPU% is the wrong signal for a memory-bound
workload.

**Pod spec for this repo.** `ai-platform/deployment.yaml` mirrors the pattern:
`Recreate` strategy (model load is heavy, avoid overlapping pods), a generous
`startupProbe` (60 failures × 5s window for ~30–90s cold start), 1Gi requested
/ 2Gi limit, 250m CPU requested (inference is memory-bound), and a health
endpoint (`/health`) once the server is up.

```
  repo                        runtime
  ┌──────────────────┐    ┌──────────────────────────────┐
  │ Qwen2.5-0.5B GGUF│──► │ llama.cpp --model …          │
  │ (491MB quantized)│    │ KV cache lives in pod RAM    │
  └──────────────────┘    │ cpu: requests=250m limit=?   │
                         │ memory: request=1Gi limit=2Gi│
                         └──────────────────────────────┘
                                     │
                         Startup: load + warmup
                         Serving: prefill → decode loop
```

## How this maps to the repo and to a platform team

The repo keeps it honest: `ai-platform/download-model.py` verifies the SHA256 of
the model before anyone asks Kubernetes to run it; `inference.Dockerfile` is
just the base image + the downloaded GGUF copied in; `deployment.yaml` adds the
service + probes. `make ai-up` downloads, builds, loads into kind, and rolls it
out. Then the API calls it from `app/llm.py` through the `INFERENCE_URL` env
(the helm chart sets it to `http://inference:8080/v1`; compose sets it to
`http://inference:8080/v1` too).

At a company, the platform team owns the GPU node pools, the KServe/vLLM
runtime images, the la-la-la autoscaling rules, and the "how much GPU does this
cost us?" dashboards. The app team is the one writing the Deployment YAML —
you learn to read its naked shape here before enterprise versions add ten
operators on top.

## Vocabulary

- **Weights** — the trained parameter values, loaded once per pod.
- **Tokenizer** — text → token IDs; token count drives cost + latency.
- **Quantization** — reducing weight precision (Q4_K_M = 4-bit) to shrink RAM
  and speed up CPU inference.
- **KV cache** — in-RAM attention state per request; grows with prompt +
  response length.
- **Prefill vs decode** — prompt processing (parallel) vs token generation
  (serial).
- **TTFT** — time to first token; the user-visible latency of one request.
- **tokens/s** — sustained throughput; the unit of scaling inference.
- **Cold start** — load + warmup time; why the startupProbe is generous.
- **Continuous batching** — interleaving decode steps across requests (vLLM).
- **Scale to zero** — run no pods when idle; backpressure on first request.
- **Model registry** — where weights are versioned and pulled from.
- **GPU time-slicing / MIG** — partitioning GPUs across pods (out of lab
  scope).
- **Recreate strategy** — delete old pod before starting new one (heavy
  load + memory constraint).

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
