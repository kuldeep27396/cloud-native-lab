# 06 — Terraform & GitOps: infrastructure as code, and Git as truth

[Course](../README.md) / [06 · Terraform and GitOps](README.md) / **1 of 3 · Theory**

## The problem this solves

Two paired pains. First: the cluster's platform-level objects (namespaces,
quotas, limit ranges, DNS zones, cloud buckets) get created by clicking UIs
or `kubectl apply -f` from someone's laptop — and nobody can answer "what does
prod actually contain?" or "rebuild this namespace exactly." Second: even with
YAML in git, the *deployed* state drifts — someone ran `kubectl delete` at 2am
and the cluster no longer matches the repo.

- **Terraform** answers the first: declarative resources + a state file +
  `plan/apply`, so infra is reviewable, diffable, and repeatable.
- **GitOps** (Argo CD here) answers the second: a controller continuously
  pulls the desired state from a git repo and forces the cluster to match —
  including undoing manual changes.

## How it works internally

**Terraform.** A directed graph of resources; `terraform plan` compares
declared config + state against live provider data and prints the delta.
`apply` executes the plan and records outcomes in the state file (locally
`terraform.tfstate` here; S3 + lock table at work). The state file is the
source of "what Terraform thinks it owns" — drift detection is just "state vs
reality" on the next plan.

```
  .tf files ──► terraform plan ──►  config ⊖ state ⊖ live = delta
                                         │
                          terraform apply│
                                         ▼
                          provider APIs (kubernetes here)  →  state file updated
```

**Argo CD Core.** A controller watching an `Application` CRD that says "repo
URL + path + target cluster/namespace." Every poll (~3 minutes default) it
renders the path (here: `kubectl kustomize` on `kustomize/overlays/dev`),
compares it to the cluster (`OutOfSync` vs `Synced`), and with
`syncPolicy.automated: prune+selfHeal` it applies the diff *and reverts manual
edits*.

```
  repo (in-cluster git mirror via gitops-push.sh)
        │  poll
        ▼
  Application (kustomize/overlays/dev → ns app)
        │  sync
        ▼
  live cluster objects  ◄──  manual kubectl delete ✗ reverted by selfHeal
```

The lab's twist: no external git account needed. `gitops/git-server.yaml` runs a
tiny `git daemon` in-cluster; `scripts/gitops-push.sh` port-forwards to it and
force-pushes `main`. At a company this is `github.com/yourorg` with a deploy
key.

## How this maps to the repo and to a platform team

`terraform/local/` manages the `lab-infra` namespace + ResourceQuota (`lab-budget`)
+ LimitRange (`lab-defaults`) — exactly the guardrails a platform team provisions
before onboarding a workload. `.github/workflows/ci.yaml` is the CI half of
GitOps: tests + image build + manifest validation on every push; Argo CD is the
CD half. `gitops/application.yaml` ties repo path → namespace with
`automated: {prune, selfHeal}` — delete a synced Deployment and watch it return.

At a company, the platform team owns the Terraform modules (quotas, network,
billing tags) and the Argo CD install; app teams PR their `overlays/<env>`
directories. The discipline: the cluster's state is whatever git says, and
Terraform owns everything below the namespace line.

## Follow the cloud deployment

The [deploy workflow](../../.github/workflows/deploy.yaml) publishes an image
tagged with the source commit. A second commit updates the production image tag.
The [OCI overlay](../../kustomize/overlays/oci-micro/kustomization.yaml) inherits
that tag. Argo CD syncs the manifest commit. The API's `/version` reports the
source commit. These two IDs can differ on a healthy deployment.

[Trace the pipeline step by step](CI-CD-DEEP-DIVE.md).

## Vocabulary

- **IaC** — infrastructure expressed declaratively in version-controlled code.
- **State file** — Terraform's record of managed resources and their remotely
  observed attributes. Never edit by hand.
- **Plan / apply** — diff-then-execute; `-detailed-exitcode` makes drift
  machine-readable (exit 2 = changes present).
- **Drift** — live infrastructure differing from code+state.
- **Provider** — plugin mapping resources to an API (`hashicorp/kubernetes`
  here).
- **Application (Argo CD)** — CRD binding repo path → cluster target.
- **Sync** — Argo's convergence run. **OutOfSync / Synced** — its verdict.
- **Prune** — delete cluster objects that disappeared from git.
- **Self-heal** — revert manual changes back to git's version.
- **Push model vs pull model** — CI runs `kubectl apply` (push) vs an
  in-cluster controller pulling from git (GitOps). Pull survives credential
  leaks and laptop-centrism.
- **App of apps** — one Argo Application rendering more Applications; the
  standard way to bootstrap a platform.
- **Kustomize as CD source** — Argo renders the kustomization itself; Helm,
  plain YAML, and Jsonnet work the same way.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
