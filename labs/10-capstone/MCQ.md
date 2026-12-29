# 10 · Incident response — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. An alert starts three minutes after a canary release. Which comparison best narrows the investigation?

- **A.** Error rates by endpoint and version before and after promotion
- **B.** The age of the cluster
- **C.** Current image sizes across all repositories
- **D.** The number of dashboard panels

<details>
<summary>Check answer 1</summary>

**A.** The comparison identifies the affected operation, time window and release. Timing alone cannot establish the cause.

</details>

## 2. Only v2 summary requests fail. All Pods are Ready. How can both observations be true?

- **A.** Ready Pods cannot return 503
- **B.** The readiness probe does not exercise every feature
- **C.** The gateway cannot route to Ready Pods
- **D.** The alert must be stale

<details>
<summary>Check answer 2</summary>

**B.** A health check can succeed while a particular code path or dependency fails. Reproduce the affected request against each version.

</details>

## 3. v1 is healthy and can carry the full load. What is the fastest reversible mitigation in this drill?

- **A.** Delete the database claim
- **B.** Route all traffic back to v1
- **C.** Increase traffic to v2
- **D.** Restart every node

<details>
<summary>Check answer 3</summary>

**B.** Removing v2 from the traffic path limits impact while preserving evidence for diagnosis. Confirm that v1 can handle the traffic.

</details>

## 4. What is the strongest evidence that mitigation worked?

- **A.** Repeated summary requests succeed and the error rate falls under representative traffic
- **B.** One Pod restarted
- **C.** The incident ticket was closed
- **D.** The route edit returned success

<details>
<summary>Check answer 4</summary>

**A.** Measure recovery on the affected operation and observe the alert window. A successful configuration change alone gives no user-facing result.

</details>

## 5. The faulty flag remains in the desired v2 manifest. What should the permanent fix include?

- **A.** Edit a live container once
- **B.** Silence the alert indefinitely
- **C.** Correct the manifest in Git and test the affected path before promotion
- **D.** Leave the failure undocumented

<details>
<summary>Check answer 5</summary>

**C.** A version-controlled fix survives reconciliation. A targeted regression check helps prevent the same configuration from returning.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
