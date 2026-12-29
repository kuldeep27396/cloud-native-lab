# 04 · Security and scheduling — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. The API process is alive but its database is briefly unavailable. Which probe should remove the API from normal Service traffic without requesting a restart?

- **A.** Readiness
- **B.** Startup
- **C.** An image build check
- **D.** Liveness

<details>
<summary>Check answer 1</summary>

**A.** A failing readiness check marks the Pod unready. A liveness failure can cause a restart, which may worsen a dependency outage.

</details>

## 2. Which value does the scheduler normally use when deciding whether a node has room for the Pod’s memory needs?

- **A.** The HPA maximum replica count
- **B.** The memory request
- **C.** The last observed peak
- **D.** The readiness timeout

<details>
<summary>Check answer 2</summary>

**B.** Scheduling accounts for requests against allocatable capacity. A memory limit constrains runtime use.

</details>

## 3. The last termination reason is `OOMKilled`. Which evidence is most relevant first?

- **A.** Memory usage, the container limit and node memory pressure
- **B.** The number of chart revisions
- **C.** The Service’s port name
- **D.** The container’s DNS suffix

<details>
<summary>Check answer 3</summary>

**A.** Memory exhaustion can occur at container or node level. Compare the limit with usage and node events before changing resources.

</details>

## 4. A voluntary node drain cannot evict another API Pod because too few healthy replicas would remain. Which object should you inspect?

- **A.** PodDisruptionBudget
- **B.** PersistentVolumeClaim
- **C.** ConfigMap
- **D.** HorizontalPodAutoscaler alone

<details>
<summary>Check answer 4</summary>

**A.** A disruption budget limits voluntary disruptions through the eviction API. It cannot prevent an unexpected node failure.

</details>

## 5. How do you check whether the API ServiceAccount may list Pods without granting it more privileges?

- **A.** Check whether the Service has endpoints
- **B.** Run `kubectl auth can-i` for that verb and resource as the ServiceAccount
- **C.** Read its CPU limit
- **D.** Run `whoami` inside its container

<details>
<summary>Check answer 5</summary>

**B.** RBAC checks an identity, verb, resource and scope. The caller needs permission to impersonate the ServiceAccount for this test.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
