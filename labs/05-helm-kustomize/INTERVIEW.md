# 05 — Helm & Kustomize: interview questions

**Q: Helm vs Kustomize — which when?**
Helm when you need templating with conditionals, dependency/sub-chart management,
and release history/rollback. Kustomize when a plain base + tiny per-env patches
suffice and you want reviewable YAML. The repo ships both so you see the tradeoff:
helm/incident-platform is the full chart; kustomize/ wraps the very same
kubernetes/ files.

Follow-ups: what's the signal your "simple kustomize" is becoming a
helm-chart-in-disguise?

**Q: What's in a chart?**
`Chart.yaml` (metadata/version), `values.yaml` (defaults), `templates/*.yaml`
(Go templates), `_helpers.tpl` (shared naming/labels), and optional CRDs/hooks.
A *release* is what happens when a chart + values land in a cluster.

Follow-ups: which of those files is where you define the contract app teams
depend on?

**Q: How do values layer?**
`values.yaml` are defaults; `-f values-<env>.yaml` overrides specific keys
(recursively); `--set` is the top layer for CI one-offs. In this repo,
`values-prod.yaml` doesn't rewrite the whole file — it changes `replicas`,
`logLevel`, `resources`, and `hpa.enabled` only.

Follow-ups: why is "copy the whole values file per env" a bug, not a style
choice?

**Q: What does `helm upgrade` actually do?**
It renders templates with merged values, diffs against the currently-installed
release, applies the delta, and records a new revision in a cluster Secret so
`helm history` and `helm rollback` work. The rollback mechanism, not the YAML
re-apply, is what Helm releases buy you.

Follow-ups: what does `helm history` show you that `kubectl get` never will?

**Q: What does `kubectl apply -k` do?**
It runs kustomize reconciliation in `kubectl`: reads `kustomization.yaml`,
loads the base resources and/or remote URLs, applies the listed
patches/transforms, then applies the rendered YAML. Client-side, no server-side
controller — your apply happens once, like a patch would.

Follow-ups: why does that matter for GitOps?

**Q: In kustomize, how do base and overlay interact for images?**
The base's `kubernetes/fundamentals/deployment.yaml` keeps the plain
`incident-api:1.0.0`. The prod overlay's `images:` transform replaces it with a
pinned GHCR tag (`images[].newName/newTag`) without touching the base —
image pinning at the environment level.

Follow-ups: what advantage does digest-tag pinning have over semantic tags?

**Q: What's wrong with `nameSuffix` on Services?**
If two overlays attach the same Service different names (`api`, `api-dev`), any
client hard-coding `api` breaks in the suffixed envs. Safe for everything
except identity-bearing objects — hence only *dev* suffixes in this repo, and
the prod overlay deliberately doesn't have one.

Follow-ups: which other object types should never be suffixed?

**Q: What does a `_helpers.tpl` get you?**
One canonical definition of `name`, `labels`, `selectorLabels` so all
templates produce the same identity values. Change the naming once, every
template shifts together. It's how charts avoid "deployment name is api-1.0
but service selects api-1.0.0".

Follow-ups: which helper here produces the labels that this repo's alerts
and ServiceMonitors match on?

**Q: How would you add a new env in Kustomize?**
A new overlay directory with its `kustomization.yaml` listing the same base
plus patches for sizing/logging/resources. In CI, `for env in dev staging prod`
loops it the same way `.github/workflows/ci.yaml` does. Review surface stays
small because the delta is the only thing you look at.

Follow-ups: when does this scale stop being enough and you want generated
environments instead?

**Q: Template vs patch — debugging cost?**
Templated YAML fails client-side before reaching the API and the error points
to the template line. A merge patch silently produces valid YAML that the
control plane rejects (or worse, accepts with wrong semantics). `helm template`
+ `helm lint` in CI catch the first class; `kubectl diff` catches
most of the second.

Follow-ups: which step in the repo's `ci.yaml` does that check for Helm?

**Q: What does `helm rollback rel 1` preserve — and what doesn't it?**
It restores revision 1's rendered resources exactly, including values like
`replicas: 1`. It does *not* roll back external state: database migrations,
jobs already run, side-effects of the previous version. Rollback the
configuration; handle data moves explicitly.

Follow-ups: why is your job once you've rolled back to fight until `helm
history` says the old revision?
