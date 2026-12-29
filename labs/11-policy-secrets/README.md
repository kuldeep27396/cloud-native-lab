# Module 11 — Admission policy (Gatekeeper) & external secrets (ESO)

Weekend-2 overflow module (~90 min). This is the "platform team says no" module:
two layers of control that sit BETWEEN developers and the cluster.

## Part A — why admission policy exists

Every YAML check so far happened *after* admission: the pod was created, then a
probe failed or an OOM killed it. Admission **webhooks** run inside the API
server's request path — an object that violates policy is **rejected before it
ever exists**, and the API server returns the reason to whoever applied it.

The flow to be able to draw in an interview:

```text
kubectl apply pod
   │
API server: authenticate (RBAC) → schema validate
   │
[mutating webhooks]   ← Istio sidecar injection, ESO? no — Gatekeeper mutation, Kyverno
   │                     defaults; ORDER MATTERS and is alphabetical-ish
[validating webhooks] ← Gatekeeper constraints live here: admit or DENY with a message
   │
etcd (object persisted)
```

**Gatekeeper (OPA)**: policy-as-code in Rego. `ConstraintTemplate` = reusable
logic + a CRD; `Constraint` = an instance with parameters and a `match` block.
Separation of concerns: platform team ships templates, teams get constraints.

**Kyverno**: the popular alternative — policies are plain YAML, no Rego. Easier
to start, less expressive. Know both names; companies use both.

What Gatekeeper is NOT: an auditor of running pods (it gates creation/update).
For "already-running violations", Gatekeeper ships `sync` + GVK reporting, or you
use Kyverno background scans / kubescape.

## Part B — why external secrets exist

Native Kubernetes Secrets are:
1. just **base64** (encoding, not encryption),
2. stored in etcd (possibly unencrypted at rest),
3. version-controlled-by-accident (the #1 way credentials leak into git),
4. without rotation.

The pattern every serious platform uses: **the cluster fetches secrets from a
real secret manager and writes them as normal K8s Secrets**. The app keeps doing
`secretKeyRef` and never knows.

**ESO** = the maintained operator for this. Vocabulary:
- `SecretStore`/`ClusterSecretStore` — WHERE (Vault, AWS/GCP/Azure SM, Akeyless…)
- `ExternalSecret` — WHICH paths map into WHICH target Secret, and how often to refresh

Our two labs:
- **Vault dev-mode** (self-hosted, in-memory, zero setup) — the classic
- **Akeyless** (SaaS free tier) — the managed path; this is also where the
  "Kubernetes External Secrets" project you may have read about lives: **KES is
  archived since 2022; ESO is its successor.** Saying that in an interview lands.

Key teaching moment: both labs write the **same target Secret** (`postgres-secret`,
already read by the app via `secretKeyRef`). Swap providers by swapping one
`SecretStore` — the app, its manifests, and its Helm values never change. THAT is
why companies adopt ESO.

Rotation/refresh semantics to internalize:
- `refreshInterval` re-fetches and patches the target Secret — rotation without
  pod restarts *only works if the app re-reads env at start*, hence the
  `rollout restart` step in our script; long-running processes hold old values.
- `creationPolicy: Owner` means ESO owns (and prunes keys of) the target Secret.
  Two owners of one Secret = the classic "who keeps overwriting my key" fight —
  in the lab we delete the manifest-created Secret first; in production the
  Secret manifest is REMOVED from Git when ESO owns it.

## Security chain this completes (where it sits)

```text
who you are     → RBAC (module 04)          authentication/authorization
what may exist  → Gatekeeper (this module)  admission policy
what may talk   → NetworkPolicy (module 04) network admission
where keys live → ESO + Vault/Akeyless      secret lifecycle
```
