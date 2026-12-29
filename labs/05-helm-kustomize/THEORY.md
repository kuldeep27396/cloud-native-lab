# 05 — Helm & Kustomize: packaging, config layering, releases

[Course](../README.md) / [05 · Helm and Kustomize](README.md) / **1 of 3 · Theory**

## The problem this solves

Raw manifests work until you have three environments. Then you either
copy-paste `kubernetes/` three times and watch them drift, or you sed-hack YAML
in a Jenkins script. Helm and Kustomize are the two dominant answers to the
same pain: **one source of truth, minimal per-environment deltas, reproducible
install/upgrade/rollback.**

- **Helm** approaches it as templating: a chart is parameterized YAML + a values
  file; a *release* is an installed chart with history.
- **Kustomize** approaches it as patching: a base of plain YAML plus overlays
  that surgically replace/patch fields. No template language.

## How it works internally

**Helm** renders `templates/*.yaml` through Go templates with `.Values` merged
from `values.yaml` + any `-f values-*.yaml` you pass. `helm upgrade` produces a
new *revision*; the cluster keeps the secret-stored history so `helm rollback`
can restore revision N exactly.

```
 helm install rel ./chart -f values-dev.yaml
        │
  values.yaml (defaults)
   + values-dev.yaml (override)     ── merge ──►  .Values
   + --set k=v                                      │
        │                                           ▼
  templates/*.yaml  ── render (Go templates) ──►  plain YAML ──► API server
        │
  release "rel" revision 1  (history for rollback)
```

**Kustomize** takes a base directory (any valid YAML) and lets an overlay name
a subset of fields to patch. `kubectl kustomize <overlay>` renders; `kubectl
apply -k <overlay>` applies. What you see in the repo — `kustomize/base` uses
the same YAML as module 02, and `overlays/dev` turns replicas 2→1,
`LOG_LEVEL=INFO→DEBUG`, and adds `nameSuffix: -dev`; `overlays/prod` goes 2→3,
raises resource requests, adds HPA/PDB resources, and repoints the image to a
pinned GHCR tag.

```
 kubernetes/fundamentals/*.yaml ──► kustomize/base (kustomization.yaml)
                                              │
              ┌───────────────────────────────┼───────────────────────────┐
              ▼                               ▼                           ▼
   overlays/dev (+ nameSuffix -dev)   overlays/staging           overlays/prod (+hpa.yaml +pdb.yaml)
              │                               │                           │
       `kubectl kustomize...` renders final YAML for apply/CI diff
```

**When a team picks one over the other:** Helm when you need release history,
dependency management, and *templated conditionals*. Kustomize when a base +
patches is enough and you want plain YAML for review. Many platform teams ship
a Helm chart as the public packaging and Kustomize overlays internally for
environments.

## How this maps to the repo and to a platform team

The repo ships both on purpose so you can contrast them on the same objects.
`helm/incident-platform` mirrors the same Deployment/StatefulSet/Service/Secret
as raw YAML, with `values.yaml` as the default and
`values-dev.yaml`/`values-prod.yaml` as the per-env delta. `kustomize/base`
points straight at `kubernetes/` so you see it as "the same manifests, patched.
"`.github/workflows/ci.yaml` runs both as part of the `manifests` job.

At a company, platform teams usually own the charts and the "supported values"
contract; app teams edit values overlays and kustomize diffs. The skill to
learn is "what actually changes per environment?" — that's almost always
smaller than you think.

## Vocabulary

- **Chart** — a packaged, versioned set of templates + default values.
- **Release** — an installed chart instance with history (revisions).
- **Values layering** — `values.yaml` defaults merged with `-f env.yaml`.
- **Template helpers** — `_helpers.tpl` shared definitions so names/labels are
  consistent across templates.
- **Rollback** — revisit a prior release revision as the one helm knows.
- **Base vs overlay** — plain YAML + per-environment patches (Kustomize).
- **Patch (strategic merge)** — replace a specific field on a typed object.
- **nameSuffix / namePrefix** — Kustomize transforms for env-mangled names.
- **Common labels** — overlay-level labels that make "everything of env=prod"
  queryable.
- **helm template** — render client-side into YAML you can diff/apply.
- **helm lint** — static check of chart correctness.
- **kustomization.yaml** — the file that tells kustomize how to merge things.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
