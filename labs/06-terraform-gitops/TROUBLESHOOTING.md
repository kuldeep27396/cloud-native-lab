# 06 — Terraform & GitOps: troubleshooting

## Case 1 — `terraform plan` errors with context / auth problems

**Diagnostic path**

```bash
terraform -chdir=terraform/local init -no-color
terraform -chdir=terraform/local providers
kubectl config current-context
kubectl config get-contexts
```

**Root cause.** `terraform/local/variables.tf` defaults `kube_context` to
`kind-lab`. If your current context is something else, the kubernetes provider
either fails with a config error or (worse) silently targets the wrong cluster.
Set the context explicitly or override the variable.

## Case 2 — `terraform apply` succeeds but the namespace/quota isn't there

**Diagnostic path**

```bash
terraform -chdir=terraform/local show
terraform -chdir=terraform/local output
kubectl get ns lab-infra
kubectl -n lab-infra get resourcequota lab-budget limitrange lab-defaults
```

**Root cause.** State file says it's applied but the cluster doesn't have it
(you deleted the cluster after a previous apply). State ≠ reality. Run
`terraform plan` — it will show all resources to recreate. Also confirm you're
not inspecting a different kube-context than the one the provider used.

## Case 3 — `terraform plan` always shows "changes present" even right after apply

**Diagnostic path**

```bash
git status terraform/local
terraform -chdir=terraform/local state list
terraform -chdir=terraform/local state show kubernetes_resource_quota_v1.lab_infra
```

**Root cause.** Two copies of the config drifted (someone ran apply locally in
another working tree with the same remote backend; or the lockfile is using a
different provider version). Check `terraform.tfstate` vs the real cluster,
and if you deliberately changed `.tf` without applying, the plan is correct —
apply to converge.

## Case 4 — `make gitops-up` fails before the Application is created

**Diagnostic path**

```bash
kubectl -n argocd get pods
kubectl -n argocd logs statefulset/argocd-application-controller --tail=20
kubectl -n argocd get deploy git-server -o wide
kubectl -n argocd logs deploy/git-server --tail=10
```

**Root cause.** Either Argo's controller can't reach the mirror (git-server
Service not up, port 9418 blocked), or the mirror repo wasn't seeded by
`gitops-push.sh` yet and Argo can't `git ls-remote` it. The
`git-server` Deployment's initConfigMap must have finished its `prepare.sh`
before pushes can succeed.

## Case 5 — `kubectl -n argocd get applications` shows `OutOfSync` and stays that way

**Diagnostic path**

```bash
kubectl -n argocd get application incident-platform-dev -o yaml | grep -A5 status
kubectl -n argocd logs statefulset/argocd-application-controller --tail=30
kubectl -n argocd get events | grep Sync
```

**Root cause.** Argo can't render the source — check that
`kustomize/overlays/dev` renders locally (`kubectl kustomize .../dev`) and
that the mirror's `main` contains the path you think it does (`git show`
HEAD's `kustomize/overlays/dev`). Argo syncs the last pushed git content,
not your uncommitted local changes.

## Case 6 — Synced, Healthy, yet `kubectl -n app get deploy` doesn't show `api-dev`

**Diagnostic path**

```bash
kubectl -n app get deploy
kubectl -n argocd get application incident-platform-dev -o jsonpath='{.status.resources[*].name}{"\n"}'
kubectl -n app get ns --show-labels
kubectl -n app get events --sort-by=.lastTimestamp | tail
```

**Root cause.** The overlay has `nameSuffix: -dev` — the Deployment is
`api-dev`, not `api`. Also: the Application's sync policy has
`CreateNamespace=true` — if the namespace wasn't created yet (fresh cluster),
Argo is managing the *first* namespace creation. Check
`{.status.resources[*].name}` for which names Argo *thinks* it synced.

## Case 7 — Self-heal takes 6 minutes instead of ~3

**Diagnostic path**

```bash
kubectl -n argocd get application incident-platform-dev -o jsonpath='{.status.sync.status}{" "}{.metadata.managedFields[0].time}{"\n"}'
kubectl -n argocd get argocds.argoproj.io argocd 2>/dev/null || echo "core install: no operator CR"
```

**Root cause.** Argo Core's default reconcile interval is long; the watch path
(Kubernetes informer cache) may not beat it, and `selfHeal` happens on
reconciliation, not on cluster events. Don't tune the timeout — live with the
poll and learn to tell "recovered by Argo" from "recovered by me."

## Case 8 — Post-apply `terraform plan -detailed-exitcode` still exits 2

**Diagnostic path**

```bash
terraform -chdir=terraform/local plan -no-color
terraform -chdir=terraform/local apply -auto-approve -no-color
terraform -chdir=terraform/local plan -no-color -detailed-exitcode
```

**Root cause.** Terraform's `apply` can say "Actions: 0 added" even when the
provider's read back a subtly-different version of the resource (e.g. API
default server-side versus your `.tf`). The canonical trick is
`terraform apply -refresh-only` to re-read, but the real fix is writing the
`.tf` the way the provider wants.
