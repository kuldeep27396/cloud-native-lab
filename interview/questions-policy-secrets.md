# Interview bank — policy & secrets (addendum to questions.md)

10 questions completing the 160-question bank → **170 total**.

**Q161: What are the two webhook phases in the API request path?**
Mutating (modify, e.g. sidecar injection) then validating (admit/deny). Both run after RBAC and schema validation, before etcd. Failure policy per webhook: Fail (fail-closed) or Ignore (fail-open) — platform teams run Gatekeeper fail-closed on critical policies.
Follow-ups: what does "fail-closed" risk during an outage?
Where: labs/11-policy-secrets

**Q162: What is a ConstraintTemplate vs a Constraint in Gatekeeper?**
Template = Rego logic + CRD definition (platform-team artifact); Constraint = instance with parameters and match rules (team artifact). Separation lets policy scale across teams without code changes.
Follow-ups: where do parameters end up in Rego? (input.parameters)
Where: labs/11-policy-secrets

**Q163: Write (verbally) a Gatekeeper rule that forbids :latest.**
For each container in the review object, if `endswith(image, ":latest")` → emit violation with the container name. Discuss: bare `image: nginx` implicitly = latest — handle the no-tag case too.
Follow-ups: how do you unit-test Rego policies? (gator / OPA test fixtures)
Where: labs/11-policy-secrets

**Q164: Why is admission policy better than a CI YAML check alone?**
CI checks one repo's intent; admission enforces the cluster's actual state against EVERY writer (humans, other operators,kubectl users). Defense in depth: CI = fast feedback, admission = enforcement at the trust boundary.
Follow-ups: what's the catch with fail-closed webhooks during controller outage?
Where: labs/11-policy-secrets

**Q165: What problems do external secret managers solve over K8s Secrets?**
Real encryption at rest, rotation, audit of reads, central access control, no credentials in Git. Delivery into pods stays a native K8s Secret via ESO.
Follow-ups: does ESO encrypt the K8s Secret? (No — it's still base64 in etcd; pair with etcd encryption-at-rest)
Where: labs/11-policy-secrets

**Q166: KES vs ESO — what changed?**
KES archived 2022; ESO successor with CRDs SecretStore/ExternalSecret, more providers, active CNCF community. KES synced pod-level-ish via same mechanism but stopped evolving.
Follow-ups: which providers does ESO support? (Vault, AWS/GCP/Azure SM, Akeyless, 1Password, GitLab, GPG/CA…)
Where: labs/11-policy-secrets

**Q167: Design secret delivery for 30 microservices on EKS.**
AWS SM (or Vault) as source; ESO with ClusterSecretStore using IRSA/workload identity (no static keys); ExternalSecret per service or template-generated; secrets injected as env via ESO-owned Secrets; rotation → Reloader/Rollouts restarts; access audit in SM; zero Secret manifests in Git.
Follow-ups: bootstrap order in a fresh cluster? (ESO + IRSA first, then apps)
Where: labs/11-policy-secrets

**Q168: Pod shows `CreateContainerConfigError` after ESO was installed. Diagnose.**
Target Secret missing/mis-synced: check `kubectl describe externalsecret` (SecretSynced? provider auth error?), SecretStore auth (token/key valid?), provider reachability (Vault address/DNS), and that no stale manifest Secret conflicts. The error means the secretKeyRef resolution failed at container start.
Follow-ups: how do you test without the app? (kubectl run a debug pod consuming the same secretKeyRef)
Where: labs/11-policy-secrets

**Q169: How does Gatekeeper handle resources that already violate policy?**
Admission only sees new/updated objects. Existing violations: enable Gatekeeper sync + use constraints' enforcementAction: warn/dryrun first, audit reports (violations.list), or Kyverno background scans. Rollout pattern: dryrun → warn → enforce.
Follow-ups: why warn-then-enforce? (teams need lead time to fix)
Where: labs/11-policy-secrets

**Q170: Your platform team says "no plaintext secrets in etcd". What do you change?**
Three layers: etcd EncryptionConfiguration (aescbc/kms provider — KMS preferred on cloud), delivery via ESO from a real secret manager, and admission policy (Gatekeeper/Kyverno) rejecting raw Secret manifests from Git to prevent regressions.
Follow-ups: what does KMS provider buy over aescbc? (cloud KMS holds the KEK; audit + revocation)
Where: labs/11-policy-secrets
