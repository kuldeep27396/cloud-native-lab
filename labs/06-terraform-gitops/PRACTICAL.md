# 06 — Terraform & GitOps: practical lab

[Course](../README.md) / [06 · Terraform and GitOps](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereq: cluster `lab` running, kubectl context `kind-lab`. Terraform installed
(`make doctor` checks it).

## 1. Terraform: provision platform guardrails

```bash
cd terraform/local
terraform init
terraform plan
```

```text
~Terraform will perform the following actions:
~  + kubernetes_namespace_v1.platform
~  + kubernetes_resource_quota_v1.lab_infra
~  + kubernetes_limit_range_v1.lab_infra
~Plan: 3 to add, 0 to change, 0 to destroy.
```

**Predict:** which file pins how Terraform reaches *this* cluster and not your
company's staging? (`providers.tf` — `config_context = "kind-lab"`, defaulted
in `variables.tf`.)

```bash
terraform apply -auto-approve
terraform output
```

```text
~namespace = "lab-infra"
~quota_pods = "20"
```

Back at repo root:

```bash
kubectl get ns lab-infra --show-labels
kubectl -n lab-infra get resourcequota lab-budget limitrange lab-defaults
```

## 2. Drift demo — the whole reason Terraform exists

Simulate someone "fixing prod" by hand:

```bash
kubectl -n lab-infra patch resourcequota lab-budget --type merge \
  -p '{"spec":{"hard":{"pods":"99"}}}'
```

**Predict:** what does `terraform plan` say now? Run it **machine-readably**:

```bash
cd terraform/local
terraform plan -no-color
terraform plan -no-color -detailed-exitcode >/dev/null; echo "exit=$?"
```

```text
~  ~ resource "kubernetes_resource_quota_v1" "lab_infra" {
~      ~ hard = { "pods" = "99" -> "20" }
~exit=2
```

Exit 2 = drift detected. `.github/workflows/ci.yaml`-style pipelines use that
exit code to gate merges. Restore truth:

```bash
terraform apply -auto-approve
terraform plan -no-color -detailed-exitcode >/dev/null; echo "exit=$?"
```

```text
~exit=0
```

## 3. Walk the CI pipeline

```bash
cat .github/workflows/ci.yaml
```

Three jobs on every push/PR: `app` (`uv sync --dev` + `pytest`), `build`
(`uv lock --locked`, buildx, docker build, import smoke test), `manifests`
(helm lint, template with dev values, Kustomize render for all four
overlays). **Predict:** which module of this course maps to each job?

## 4. GitOps: Argo CD Core + the in-cluster mirror

```bash
make gitops-up
```

```text
~namespace/argocd created
~deployment.apps/argocd-application-controller condition met
~deployment.apps/git-server created
~==> pushed main to in-cluster mirror; Argo CD will sync within ~3 min
~application.argoproj.io/incident-platform-dev created
```

**Predict:** `scripts/gitops-push.sh` force-pushed `HEAD:main`. Why `--force`?
(Mirror converges to whatever the repo says — history can be rewritten.) Read
`gitops/application.yaml`: it watches `kustomize/overlays/dev` → namespace `app`
with `prune + selfHeal`.

```bash
kubectl -n argocd get applications
kubectl -n app get deploy -l platform.example.com/managed-by
```

```text
~NAME                     SYNC STATUS   HEALTH STATUS
~incident-platform-dev    Synced        Healthy
~api-dev   postgres-dev
```

(The dev overlay's `nameSuffix: -dev` is why these names differ from module
02's raw `deploy/api`, which still lives alongside them.)

## 5. Self-heal: fight the controller and lose

```bash
kubectl -n app delete deploy api-dev
kubectl -n app get deploy api-dev
```

```text
~deployment.apps "api-dev" deleted
~(a few seconds to ~3 min later)
~api-dev   1/1   Running
```

**Predict:** how fast does it come back — immediately, or on Argo's next poll?
Worst case is the ~3-minute reconcile interval; Argo's controller often notices
faster via watch, but the guarantee is the poll. Wait for it; don't fix it by
hand — that's the anti-lesson this module exists to teach.

```bash
make gitops-test
```

## Done when

- [ ] `terraform plan -detailed-exitcode` printed exit 2 after your manual patch, exit 0 after apply.
- [ ] You can name each CI job's purpose from `ci.yaml`.
- [ ] `kubectl -n argocd get applications` shows `Synced`.
- [ ] You deleted `api-dev` and watched Argo resurrect it without touching kubectl again.

## At work this week

Take one namespace your team manages by hand and write the
namespace/quota/limit-range as 40 lines of Terraform in the shape of
`terraform/local/main.tf`. No module structure, no workspaces — just stop SSHing
into things.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 07 · Observability →](../07-observability/README.md)**
