# Module 11 — interview questions

**Q: Where do admission webhooks sit, and what's the difference between mutating and validating?**
After authentication/authorization and schema validation, before persistence. Mutating webhooks modify the object (Istio sidecar injection is one); validating webhooks admit/reject. Order matters: mutations run first, and a later validator sees the mutated object.
Follow-ups: what happens if a webhook is down? (failurePolicy Fail vs Ignore — fail-closed vs fail-open)
Where it lives: labs/11-policy-secrets

**Q: Gatekeeper vs Kyverno — how do you choose?**
Same job, different language: Gatekeeper uses OPA/Rego (ConstraintTemplates are code — expressive, testable, steeper curve); Kyverno policies are plain YAML (fast adoption, less expressive). Choose by team skill and existing OPA investment; both are CNCF-graduated ecosystem staples.
Follow-ups: what is OPA outside Kubernetes? (policy engine for anything JSON — Terraform, API gateways)
Where it lives: labs/11-policy-secrets

**Q: Your cluster rejects a Deployment with "uses :latest — pin an immutable tag". Where did that come from?**
A Gatekeeper Constraint (e.g. K8sDisallowLatest) matched the object in the validating-webhook path and denied admission before persistence. Check `kubectl get constraints`, the Gatekeeper controller logs, and the API error text which quotes the Rego `msg`.
Follow-ups: how do you exempt a namespace? (constraint `match.excludedNamespaces`)
Where it lives: labs/11-policy-secrets

**Q: Why are native Kubernetes Secrets not enough?**
base64 is encoding not encryption; etcd-at-rest may be unencrypted; they sit in Git by accident; no rotation story; no audit trail of reads. They're fine as the *in-cluster delivery format* — the question is where the source of truth lives.
Follow-ups: what is encryption-at-rest for Secrets? (EncryptionConfiguration for etcd)
Where it lives: labs/11-policy-secrets

**Q: What is the KES→ESO story?**
Kubernetes External Secrets (KES) is archived (2022); External Secrets Operator is its successor and the de-facto standard. If a job description says KES, the platform almost certainly runs ESO now.
Follow-ups: what replaced CronJob-sync hacks? (ESO reconcile loop with refreshInterval)
Where it lives: labs/11-policy-secrets

**Q: Explain SecretStore vs ExternalSecret vs the target Secret.**
SecretStore = connection+auth to a backend (namespaced; ClusterSecretStore is cluster-wide). ExternalSecret = mapping from backend paths to a target Secret's keys, with refresh interval. The target Secret is an ordinary K8s Secret ESO creates/updates — apps consume it unchanged via secretKeyRef.
Follow-ups: ClusterSecretStore tradeoff? (one auth config; broader blast radius)
Where it lives: labs/11-policy-secrets

**Q: Vault vs Akeyless vs AWS Secrets Manager — how do you decide?**
Deployment model first: self-hosted (Vault — control, ops burden), SaaS (Akeyless — fast, managed, gateway for hybrid), cloud-native (AWS SM — trivially right if you're all-in on AWS). ESO makes the backend swappable, so the app layer doesn't care.
Follow-ups: what is Vault transit? (encryption-as-a-service — a different job than secret storage)
Where it lives: labs/11-policy-secrets

**Q: A secret rotated in Vault. Do pods pick it up?**
ESO patches the target Secret within refreshInterval, but running processes keep their old env. Env-var consumers need a rollout restart; file-mounted Secrets update in-place (kubelet sync) but apps must reload. This is why prod does restart-orchestration (Reloader/Argo Rollouts) on secret change.
Follow-ups: how would you prove rotation end-to-end? (checksum annotation change → trigger → verify new value in pod)
Where it lives: labs/11-policy-secrets

**Q: How do you keep secrets out of Git in a GitOps world?**
ESO owns target Secrets, and only non-sensitive references (ExternalSecret manifests, store names) live in Git; backend auth via short-lived tokens (workload identity) or Sealed-Secrets/SOPS for the bootstrap case. Never commit Secret manifests — our lab's `secret.example.yaml` exists precisely to discuss this.
Follow-ups: bootstrap problem — how does ESO auth to the backend before secrets exist? (K8s SA auth methods, cloud workload identity)
Where it lives: labs/11-policy-secrets

**Q: What does creationPolicy: Owner mean, and what breaks if two systems write the same Secret?**
ESO creates and prunes the target Secret's keys to match its spec. A second writer (another ESO, a manifest, an operator) causes an update fight — flapping values, surprise deletions. One owner per Secret, enforced by convention and review.
Follow-ups: how do you detect the fight? (ArgoCD OutOfSync loop + ESO reconcile logs)
Where it lives: labs/11-policy-secrets
