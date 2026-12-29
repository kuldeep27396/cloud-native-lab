# 03 · Networking and storage — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. From a Pod in `app`, what does the normal ClusterIP Service name `api` resolve to?

- **A.** The public worker IP
- **B.** The Service’s virtual IP
- **C.** The PostgreSQL Pod IP
- **D.** Every node IP

<details>
<summary>Check answer 1</summary>

**B.** Cluster DNS returns the ClusterIP for a normal IPv4 Service. Service routing then selects a backend.

</details>

## 2. The PostgreSQL Service is headless. What should a DNS lookup normally return when its single backing Pod is ready?

- **A.** A dedicated virtual IP
- **B.** The backing Pod’s address
- **C.** The API ClusterIP
- **D.** A cloud load balancer address

<details>
<summary>Check answer 2</summary>

**B.** A headless Service has `clusterIP: None`. DNS publishes eligible endpoint addresses directly.

</details>

## 3. The API Service exists, but no endpoints appear after a label change. What should you compare first?

- **A.** The Service selector and Pod labels
- **B.** PVC capacity and node disk size
- **C.** The DNS TTL and HTTP timeout
- **D.** The Dockerfile and the image size

<details>
<summary>Check answer 3</summary>

**A.** A selector-based Service uses matching Pods to populate its EndpointSlices. A label mismatch can leave it with no backends.

</details>

## 4. You delete `postgres-0` while keeping its claim and volume. How can the new Pod recover the same rows?

- **A.** The StatefulSet reuses the claim associated with ordinal zero
- **B.** The container image was changed automatically
- **C.** CoreDNS restores the database
- **D.** The old Pod IP contains the rows

<details>
<summary>Check answer 4</summary>

**A.** The replacement keeps the same ordinal and reconnects to its existing persistent storage. A persistent volume still needs backups.

</details>

## 5. Only API Pods should initiate TCP connections to PostgreSQL on port 5432. Which control directly expresses that rule?

- **A.** A readiness probe
- **B.** An ingress NetworkPolicy selecting database Pods and allowing the API source and port
- **C.** A larger storage request
- **D.** A headless Service

<details>
<summary>Check answer 5</summary>

**B.** With a policy-enforcing network plugin, ingress rules can restrict sources and ports. Check for other policies that also allow traffic.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
