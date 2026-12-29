# 06 · Terraform and GitOps — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. After a manual change, `terraform plan -detailed-exitcode` returns 2. What happened?

- **A.** The plan succeeded and contains changes
- **B.** The provider failed to authenticate
- **C.** Terraform applied two changes
- **D.** No differences were detected

<details>
<summary>Check answer 1</summary>

**A.** With this option, 0 means an empty plan, 1 means an error and 2 means a nonempty plan. Review the proposed changes before applying.

</details>

## 2. Which file records the association between a Terraform resource address and the live object it manages?

- **A.** The application log
- **B.** The Terraform state file
- **C.** The Dockerfile
- **D.** The Helm values file

<details>
<summary>Check answer 2</summary>

**B.** Terraform uses state to track object identities. State may contain sensitive data and needs protected storage.

</details>

## 3. Argo CD restores a managed Deployment after someone deletes it manually. Which automated sync option explains this?

- **A.** Pruning
- **B.** Self-healing
- **C.** A health probe
- **D.** Image caching

<details>
<summary>Check answer 3</summary>

**B.** Self-healing repairs differences introduced in the live cluster. Pruning removes managed objects that have disappeared from the desired manifests.

</details>

## 4. The image exists in GHCR, but Git still points at the previous tag. In this repo, what should you check next?

- **A.** The workflow’s `bump-manifest` job
- **B.** The database initialization SQL
- **C.** The Pod DNS configuration
- **D.** The TLS issuer

<details>
<summary>Check answer 4</summary>

**A.** The workflow updates the production image tag in Git. The OCI overlay inherits it, so publishing to GHCR alone does not update desired state.

</details>

## 5. Argo CD shows revision B, while `/version` reports commit A. B only changed the image tag to `sha-A`. What does this mean?

- **A.** The app reports the source commit and Argo CD reports the manifest commit
- **B.** The worker must have a stale certificate
- **C.** Argo CD ignored the manifest
- **D.** A rollback occurred

<details>
<summary>Check answer 5</summary>

**A.** The image embeds its build commit. A later bot commit selects that image for deployment. Both IDs are expected here.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
