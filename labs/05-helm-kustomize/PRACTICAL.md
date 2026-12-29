# 05 — Helm & Kustomize: practical lab

[Course](../README.md) / [05 · Helm and Kustomize](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereq: `make doctor` OK, `helm` installed, cluster `lab` exists (module 02).

## 1. Lint + render the chart before installing

```bash
helm lint helm/incident-platform
helm template dev helm/incident-platform -f helm/incident-platform/values-dev.yaml | head -40
helm template prod helm/incident-platform -f helm/incident-platform/values-prod.yaml | head -40
```

**Predict:** where does the line `image: "incident-api:1.0.0"` get its `1.0.0`
from? Which values file would change it to `1.0.1` in CI?

Diff the two renders to see what's actually per-environment:

```bash
diff <(helm template dev helm/incident-platform -f helm/incident-platform/values-dev.yaml) \
     <(helm template prod helm/incident-platform -f helm/incident-platform/values-prod.yaml)
```

```text
~<   replicas: 1         LOG_LEVEL: DEBUG
~>   replicas: 3         LOG_LEVEL: WARNING   HPA enabled
```

## 2. Install, upgrade, rollback — revision history in action

```bash
helm upgrade --install rel-dev helm/incident-platform -n helm-lab --create-namespace \
  -f helm/incident-platform/values-dev.yaml
helm history rel-dev -n helm-lab
```

**Predict:** upgrading with values-prod.yaml — what does `helm history` show
after, and does `kubectl get pods -n helm-lab` show 1 or 3 replicas?

```bash
helm upgrade rel-dev helm/incident-platform -n helm-lab \
  -f helm/incident-platform/values-prod.yaml
helm history rel-dev -n helm-lab
kubectl -n helm-lab get pods
helm rollback rel-dev 1 -n helm-lab
kubectl -n helm-lab get pods
```

The rollback restores exactly what revision 1 rendered: 1 replica, `DEBUG`
log level. That's the "undo" that raw `kubectl apply` doesn't give you.

```bash
helm uninstall rel-dev -n helm-lab >/dev/null
```

## 3. Kustomize: render every overlay and diff

```bash
for env in dev staging prod; do kubectl kustomize kustomize/overlays/$env >/dev/null; done
diff <(kubectl kustomize kustomize/overlays/dev) <(kubectl kustomize kustomize/overlays/prod) | head -60
```

**Predict:** which object does the prod overlay add that the dev overlay doesn't?
(HPA and PDB — read `kustomize/overlays/prod/kustomization.yaml`.)

Now apply dev, upgrade to prod, and see the drift:

```bash
kubectl apply -k kustomize/overlays/dev
kubectl -n app get pods -l env=dev
kubectl apply -k kustomize/overlays/prod
kubectl -n app get pods -l env=prod
kubectl -n app get hpa,pdb
```

**Predict:** what does the prod overlay's `images:` transform do to the
Deployment's `image:` field, and why is that stronger than editing `tag:` in
values? (Answer: it pins a specific GHCR digest-tagged image — no mutable tag.)

Then clean up the overlaid copies so module 06's GitOps flow owns the namespace:

```bash
kubectl delete -k kustomize/overlays/prod --ignore-not-found
kubectl delete -k kustomize/overlays/dev --ignore-not-found
```

## 4. Same command CI runs

`.github/workflows/ci.yaml` runs both renderers in the `manifests` job:

```bash
for env in dev staging prod; do
  helm template $env helm/incident-platform -f helm/incident-platform/values-$env.yaml >/dev/null
  kubectl kustomize kustomize/overlays/$env >/dev/null
done
```

Both must render with no error before merging.

## Done when

- [ ] `helm lint` passes and both `helm template` renders succeed.
- [ ] You upgraded a Helm release and rolled it back to revision 1.
- [ ] `kubectl apply -k kustomize/overlays/dev` then `.../prod` changed replicas + LOG_LEVEL without editing the base.
- [ ] The CI one-liner rendered every env cleanly.

## At work this week

Find one service where every environment differs only in replicas/resources.
Convert it to a Helm chart with one `values-<env>.yaml` per env — or if the
values layer is trivial, to kustomize overlays. Your PR should be smaller than
the original manifest set.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 06 · Terraform and GitOps →](../06-terraform-gitops/README.md)**
