# 09 · AI inference — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. What is the primary reason to use quantized model weights in this CPU lab?

- **A.** Eliminate prompt processing
- **B.** Reduce weight storage and memory requirements
- **C.** Remove the need for model validation
- **D.** Guarantee perfect summaries

<details>
<summary>Check answer 1</summary>

**B.** Lower precision can reduce the memory required for weights. Measure quality and performance because both depend on the model and hardware.

</details>

## 2. Users wait a long time before any text appears, then tokens arrive quickly. Which measurement best captures their initial delay?

- **A.** Image layer count
- **B.** Final response length
- **C.** Time to first token
- **D.** Steady-state tokens per second

<details>
<summary>Check answer 2</summary>

**C.** Time to first token includes the wait before generation becomes visible. Decode speed describes what happens after that.

</details>

## 3. After the first token, 80 more tokens arrive in four seconds. What is the average decode rate over those four seconds?

- **A.** 16 tokens/s
- **B.** 80 tokens/s
- **C.** 4 tokens/s
- **D.** 20 tokens/s

<details>
<summary>Check answer 3</summary>

**D.** Divide 80 generated tokens by four seconds. Keep the initial wait separate when calculating this rate.

</details>

## 4. The server needs 60 seconds to load its weights. How can Kubernetes avoid restarting it during normal initialization while still detecting a stuck start?

- **A.** Lower the memory limit
- **B.** Disable all probes permanently
- **C.** Increase the Service port
- **D.** Configure a startup probe with enough time for loading

<details>
<summary>Check answer 4</summary>

**D.** A startup probe delays liveness and readiness checks until initialization succeeds. Its failure threshold and period bound the startup window.

</details>

## 5. The inference Deployment scales to zero. Existing incidents are still readable, but summaries return 503. Which interpretation fits?

- **A.** All API traffic is blocked
- **B.** A dependent feature is unavailable while core reads still work
- **C.** PostgreSQL has lost its data
- **D.** The model file must be corrupt

<details>
<summary>Check answer 5</summary>

**B.** Summary generation needs the inference service. The incident read path can still use PostgreSQL independently.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
