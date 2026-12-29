# 05 — Helm & Kustomize: troubleshooting

## Case 1 — `helm lint` fails for a chart that used to work

**Diagnostic path**

```bash
helm lint helm/incident-platform
helm template dev helm/incident-platform -f helm/incident-platform/values-dev.yaml
helm dependency list helm/incident-platform
```

**Root cause.** Usually a templating typo (missing `{{ end }}`, wrong
`.Values` path) or a missing dependency. `helm lint` finds schema and structure
problems; `helm template` finds the syntax one. Which one fails tells you
whether it's YAML-producing or value-consuming.

## Case 2 — `helm upgrade` succeeds but pods run the old image

**Diagnostic path**

```bash
helm history rel-dev -n helm-lab
helm get values rel-dev -n helm-lab
helm template rel-dev -n helm-lab | grep -E 'image:|replicas:'
kubectl -n helm-lab get pods -l app=api -o jsonpath='{.items[0].spec.containers[0].image}{"\n"}'
```

**Root cause.** `-f values-prod.yaml` wasn't passed on the upgrade (the release
kept the previous values), or the deployment didn't roll because the pod
template hash didn't change. `helm get values` shows what was merged, not
what you meant to merge.

## Case 3 — `helm rollback rel-dev 1` appears to do nothing

**Diagnostic path**

```bash
helm history rel-dev -n helm-lab
helm get manifest rel-dev -n helm-lab --revision 1 | head
kubectl -n helm-lab rollout status deploy/api
kubectl -n helm-lab get pods
```

**Root cause.** The rollback restored revision 1's YAML, but the app pod image
path changed outside helm (a manual `kubectl set image` or a different
ResourceQuota from terraform/local) or the serviceaccount annotation from an
Istio namespace label is a cluster-side mutation beyond Helm's release model.
Helm only manages what was rendered into the release.

## Case 4 — `kubectl apply -k overlays/dev` applies the wrong namespace

**Diagnostic path**

```bash
kubectl apply -k kustomize/overlays/dev --dry-run=client -o yaml | head -20
cat kustomize/overlays/dev/kustomization.yaml | grep namespace
```

**Root cause.** Overlays that set `namespace:` in `kustomization.yaml` always
land there regardless of your current `-n` flag; overlays without it land in
whatever namespace you pass. In this repo the base resources have
`namespace: app` explicitly, so the overlay follows.

## Case 5 — Image is right locally but wrong in prod after `apply -k prod`

**Diagnostic path**

```bash
kubectl kustomize kustomize/overlays/prod | grep -A1 'image:'
kubectl -n app get deploy/api -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
git log --oneline -3 -- kustomize/overlays/prod/kustomization.yaml
```

**Root cause.** The prod overlay pins a specific GHCR tag via `images:`; if
the pinned SHA doesn't exist in the registry anymore (or was rebuilt over),
you get a pod that can't pull that tag. `images:` transforms don't validate
existence — the kubelet discovers that at pull time.

## Case 6 — `helm rollback` after Argo CD created a conflicting release fails

**Diagnostic path**

```bash
helm list -n helm-lab -a
kubectl -n helm-lab get secrets -l owner=helm
kubectl -n argocd get applications
```

**Root cause.** You have two sources of truth: Argo CD syncing from
`gitops/application.yaml` and a Helm release of the same objects. They fight —
one applies, the other re-applies, they drift. Pick one and migrate the
flagship services; Helm and GitOps both claim the same resources is the
worst possible in-between state.

## Case 7 — kustomize patch exists but the value didn't change in the render

**Diagnostic path**

```bash
kubectl kustomize kustomize/overlays/prod | grep -B1 -A3 'replicas'
kubectl apply -k kustomize/overlays/prod --dry-run=server
kubectl kustomize kustomize/overlays/prod | grep -A5 'containers:'
```

**Root cause.** The `target:` in the patch didn't match by name or label, or
the value was applied but a later patch/file overrode it. Kustomize silently
no-ops on unmatched targets — check the render before applying.
