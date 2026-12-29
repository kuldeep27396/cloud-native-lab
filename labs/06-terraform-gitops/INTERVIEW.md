# 06 — Terraform & GitOps: interview questions

**Q: What problem does IaC solve that a runbook doesn't?**
A runbook is a description of what to do; IaC is a machine-checkable description
of what should be, with a plan/apply loop and drift detection. The difference
matters at 3am: `terraform plan` against reality catches the manual change a
runbook would have missed forever.

Follow-ups: what's the difference between IaC and CM (config management)?

**Q: Explain the three-way diff in Terraform.**
Config (`.tf` files) vs state (`terraform.tfstate`) vs live data read from the
provider. Plan = config ⊖ state ⊖ live. Two identical `.tf` files can plan
differently depending on the state file and the provider's current truth.

Follow-ups: which file do you never commit, and why?

**Q: What does `terraform plan -detailed-exitcode` buy CI?**
0 means no change, 1 means error, 2 means proposed changes would be applied. A
pipeline or cron with that exit code can alert for drift without ever applying
anything. That one flag is how the cheapest drift detection systems work.

Follow-ups: what does `exit 2` mean in the lab's drift demo?

**Q: What's the difference between Terraform state and Kubernetes desired state in Git?**
Terraform's state is its bookkeeping of things it *thinks* was applied.
`gitops/application.yaml` + the mirror hold the desired state that Argo
enforces. Terraform owns namespaces/quotas; Argo owns what's inside them.
They serve different purposes and fight only when they both manage the same
objects.

Follow-ups: which should own a ResourceQuota inside `lab-infra`?

**Q: What is "drift" and how do you get it?**
Live infra diverging from the source of truth (`.tf` + state, or Git). Manual
`kubectl patch` of a Terraform-owned quota is the lab example. You get drift
when people touch things outside the pipeline.

Follow-ups: which pipeline in `.github/workflows/ci.yaml` detects it?

**Q: What problem does GitOps solve that the same CI-apply pipeline doesn't?**
A CI pipeline that runs `kubectl apply` requires the CI/CD runner to hold
production credentials; any compromised runner forks the cluster. GitOps pulls
from inside the cluster with no outward credential, and the control loop
converges continuously instead of only on push. It's also the natural answer
to 2am manual edits.

Follow-ups: what does `prune + selfHeal` do to a manual `kubectl delete`?

**Q: What does the Argo CD Application CRD actually specify?**
Source (repo, revision, path), destination (cluster, namespace), and the sync
policy. `gitops/application.yaml` points at `kustomize/overlays/dev` on the
in-cluster mirror, deploys to `app`, with `automated` + `prune + selfHeal` +
`CreateNamespace=true`. That's the whole contract.

Follow-ups: how do you express "two environments, same repo"?

**Q: Why does the lab run a git *server inside* the cluster?**
To exercise the pull model without needing a GitHub account or secret.
`gitops/git-server.yaml` runs a bare git daemon in ns argocd;
`scripts/gitops-push.sh` port-forwards 9418 and force-pushes main. The
mechanics (port-forward → push → argo polls it) are the same as a real remote.

Follow-ups: what's the company-scale replacement for this lab object?

**Q: What does `selfHeal` in an Application protect against?**
Manual changes: labels, deletions, edits someone applies directly to the
cluster. With `automated: prune + selfHeal` Argo re-applies the Git truth on
its next sync pass — typically a few minutes. This is the answer to "my change
was overwritten by a bot."

Follow-ups: what's the immediate-correct way to make the change persistent?

**Q: When should Terraform NOT manage something Kubernetes-y?**
When it's in the application layer, frequently changed by CI pipelines, or needs
to be reconciled from Git. Terraform owns the platform floor (namespaces,
quotas, limits); the app teams use GitOps (Argo) or Helm/CI for everything
above it. `terraform/local/` is intentionally just that floor.

Follow-ups: which objects would you *stop* moving into Terraform?

**Q: What does `outputs.tf` turn terraform/local into?**
A machine-readable contract for consumers: the namespace name and the quota
value (pods) are exposed as outputs other code can read. At company scale
these become the inputs to the CI/CD pipeline that onboards namespaces.

Follow-ups: how would EKS's terraform look at this shape?
