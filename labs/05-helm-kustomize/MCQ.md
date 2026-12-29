# 05 · Helm and Kustomize — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. Which command lets you inspect the chart’s YAML with production values before installing a release?

- **A.** `kubectl get events`
- **B.** `helm template` with the production values file
- **C.** `helm history`
- **D.** `helm rollback`

<details>
<summary>Check answer 1</summary>

**B.** Template rendering shows the generated manifests. Linting checks the chart, and server-side validation can catch additional problems.

</details>

## 2. You need the revision number for a previous successful release. Where do you find it?

- **A.** `docker history`
- **B.** `helm history`
- **C.** `helm repo list`
- **D.** `kubectl get nodes`

<details>
<summary>Check answer 2</summary>

**B.** Helm records revisions per release. Check the release namespace before choosing the target for rollback.

</details>

## 3. Revision 3 is broken. What happens after a successful `helm rollback` to revision 1?

- **A.** A new revision restores the earlier release configuration
- **B.** The cluster itself is recreated
- **C.** All release history is erased
- **D.** The chart source in Git is rewritten

<details>
<summary>Check answer 3</summary>

**A.** Rollback adds a revision to release history. Independently stored application data may still require its own recovery procedure.

</details>

## 4. Only the development environment needs a different log level. Where should the Kustomize change live?

- **A.** In the running Pod only
- **B.** In every environment’s copy of the base
- **C.** In a patch or customization in the dev overlay
- **D.** In the cluster DNS configuration

<details>
<summary>Check answer 4</summary>

**C.** The overlay carries the environment-specific difference while all environments keep sharing the base.

</details>

## 5. What does a successful `make kustomize-test` establish?

- **A.** The production database has a backup
- **B.** Every image can be pulled
- **C.** The configured overlays render successfully
- **D.** Every Pod passed its readiness probe

<details>
<summary>Check answer 5</summary>

**C.** The test builds manifests for the overlays. Image access, admission and application health still require runtime checks.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
