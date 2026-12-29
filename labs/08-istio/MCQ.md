# 08 · Istio — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. Which Istio resource assigns HTTP route weights for the two API versions in this lab?

- **A.** PeerAuthentication
- **B.** DestinationRule
- **C.** VirtualService
- **D.** Gateway

<details>
<summary>Check answer 1</summary>

**C.** The VirtualService chooses route destinations and weights. The Gateway configures the listener and the DestinationRule defines the subsets.

</details>

## 2. What ties the subset name `v2` to the intended backend Pods?

- **A.** A DestinationRule subset with matching labels
- **B.** The namespace name alone
- **C.** The gateway’s external IP
- **D.** A container image tag alone

<details>
<summary>Check answer 2</summary>

**A.** The subset selects endpoints with the specified labels. Check the actual Pod labels if a subset has no usable backends.

</details>

## 3. A 90/10 route produces 13 responses from v2 in 100 independent requests. What should you conclude?

- **A.** This can happen by chance; repeat with a larger sample
- **B.** The route is definitely broken
- **C.** The weight was automatically changed
- **D.** Exactly 13% of Pods run v2

<details>
<summary>Check answer 3</summary>

**A.** Weights describe the expected traffic share. A sample of 100 requests can vary around that expectation.

</details>

## 4. After `STRICT` peer authentication is enabled, a plaintext client fails but the mesh gateway works. Why?

- **A.** The client needs more CPU
- **B.** The workload requires mutual TLS
- **C.** The Service was deleted
- **D.** The Pod lost its label

<details>
<summary>Check answer 4</summary>

**B.** Strict peer authentication requires a valid mesh mTLS connection. A plaintext client cannot complete it.

</details>

## 5. Both clients establish valid mesh mTLS, but only one service identity should be allowed to call the API. Which control fits?

- **A.** A readiness probe
- **B.** AuthorizationPolicy
- **C.** A traffic weight
- **D.** A retry policy

<details>
<summary>Check answer 5</summary>

**B.** mTLS authenticates the peer. An authorization rule can then restrict the allowed source identity and operation.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
