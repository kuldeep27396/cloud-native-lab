# 02 · Kubernetes core — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. The Deployment requests two replicas. You delete one managed Pod. What normally creates its replacement?

- **A.** CoreDNS
- **B.** The ReplicaSet controller
- **C.** The Service
- **D.** The scheduler

<details>
<summary>Check answer 1</summary>

**B.** The ReplicaSet controller restores the requested count. The scheduler then selects a node for the new Pod.

</details>

## 2. A new Pod is Pending and has no node assigned. Which component is responsible for selecting a suitable node?

- **A.** The kubelet
- **B.** The container runtime
- **C.** The scheduler
- **D.** The Ingress controller

<details>
<summary>Check answer 2</summary>

**C.** The scheduler evaluates resource requests and placement constraints. A kubelet starts the assigned workload on its node.

</details>

## 3. The API Pod is replaced. Which address should another workload use to keep reaching the API across replacements?

- **A.** The worker’s hostname
- **B.** The deleted Pod’s IP
- **C.** The newest container ID
- **D.** The API Service DNS name

<details>
<summary>Check answer 3</summary>

**D.** The Service provides a stable name while the ready backend addresses in its EndpointSlices change.

</details>

## 4. A Pod shows `ImagePullBackOff`. Where would you first look for the exact image pull error?

- **A.** The Service port list
- **B.** The logs of the application that has yet to start
- **C.** The Events section of `kubectl describe pod`
- **D.** The database schema

<details>
<summary>Check answer 4</summary>

**C.** Kubelet events record the failed pull and often identify a missing tag or a registry access problem before the application starts.

</details>

## 5. You want a new API image to survive the next Pod replacement. Which object should you update in a plain Deployment-managed lab?

- **A.** The Deployment’s Pod template
- **B.** The current Pod’s writable filesystem
- **C.** The EndpointSlice
- **D.** The container runtime cache only

<details>
<summary>Check answer 5</summary>

**A.** The Pod template describes future replicas. Changing its image starts a rollout. With GitOps, make the change in the managed manifest.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
