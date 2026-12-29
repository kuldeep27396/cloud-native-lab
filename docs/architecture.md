# incident-platform — end-to-end architecture

One small incident-management API, exercised through every layer of a real platform:
Docker → Kubernetes → Helm/Kustomize → Terraform guardrails → GitOps delivery →
Prometheus/Grafana → Istio traffic management → CPU LLM inference.
This document is the map: the request path, the delivery path, and the control loops.

## The application

- **API**: FastAPI (`app/main.py`) — CRUD for incidents on port **8080**, plus `/healthz`,
  `/readyz`, `/metrics`, and an AI-summary path that calls an OpenAI-compatible inference server.
- **Database**: PostgreSQL 16 (`postgres:16-alpine`), initialized once by a Job (`kubernetes/workloads/job-db-init.yaml`).
- **Inference**: llama.cpp server (`ai-platform/`) serving **Qwen2.5-0.5B-Instruct GGUF Q4_K_M**
  (~491 MB, SHA256-verified download). The app reaches it via `INFERENCE_URL`
  (`http://inference:8080/v1` in-cluster, `http://localhost:8090/v1` locally) with a 10 s timeout
  and degrades gracefully when inference fails.
- **Config**: env vars from a ConfigMap (`api-config`) and a Secret (`postgres-secret` for `DATABASE_URL`).
  Fault toggles (`LAB_BREAK_READINESS`, `LAB_SLOW_DB_SECONDS`, `LAB_INFERENCE_FAIL`) are lab-only.

## Local machine

- Docker runs on **colima** (4 CPU / 6 GB) — the sizing constraint every module respects.
- Kubernetes is **kind** cluster `lab` (context `kind-lab`): 1 control-plane + 2 workers
  labeled `zone: z1` / `zone: z2` (`cluster/kind-multi.yaml`). The control-plane node maps
  container port 30080 → host port 80, which is how the Istio gateway becomes `http://localhost`.
  `cluster/kind-single.yaml` (1 node) exists for heavy labs.
- Check `kubectl config current-context` before a local exercise. Use `kind-lab`.

## Request path

```
  user / browser
       │  http://localhost/incidents
       ▼
  kind extraPortMappings            host :80 ──► node container :30080
       │
       ▼
  Service istio-ingressgateway      NodePort 30080  (istio-system)
       │
       ▼
  istio-ingressgateway pod (Envoy)
       │  Gateway api-gateway      :80, hosts ["*"]
       ▼
  VirtualService api                weights ─ e.g. 90% v1 / 10% v2   (istio/traffic-management/canary.yaml)
       │  mTLS to the pod's sidecar (PeerAuthentication STRICT once enabled)
       ▼
  Service api (ClusterIP :80)  ──►  api pod :8080   (2 replicas, spread across workers)
       │                            FastAPI + envoy sidecar
       ├──────────────► Service postgres :5432 ──► postgres-0 (StatefulSet, PVC)
       │                            NetworkPolicy: only pods labeled app=api may reach 5432
       └──────────────► Service inference :8080 ──► llama.cpp server pod
                                POST /v1/chat/completions, 10 s timeout, degrade on error
```

OCI runs a smaller stack: k3s on two E2 Micros, one API replica and a PostgreSQL
StatefulSet with a worker-local volume. Access the API with `kubectl port-forward`.
The mesh and inference exercises run separately on kind.

Note on probes: the API exposes `/healthz` (liveness + startup) and `/readyz` (readiness).
The inference pod's `startupProbe` allows up to 60 × 5 s because model load is slow on CPU,
and its Deployment uses `strategy: Recreate` so two model servers never coexist in RAM.

## Delivery path

On OCI, a push to `main` starts `deploy.yaml`: pytest → Buildx (amd64 + arm64)
→ GHCR → a bot commit changing the image tag in `overlays/prod`. Argo CD
tracks `overlays/oci-micro` on GitHub, which inherits that tag. The `ci.yaml`
checks run in parallel. For the local exercise, push to the mirror manually:

```
  git push / PR
       │
       ▼
  GitHub Actions (.github/workflows/ci.yaml)
       ├─ app:       uv sync --dev → uv run pytest -q
       ├─ build:     docker build docker/Dockerfile → python -c "import app.main" smoke
       └─ manifests: helm lint · helm template (dev values) · make kustomize-test
       │
       ▼
  make gitops-up (local kind)
       │
       ▼
  scripts/gitops-push.sh              commits + pushes repo to the in-cluster git mirror
       │                              git://git-server.argocd:9418/mirror.git   (gitops/git-server.yaml)
       ▼
  Argo CD (Core, ns argocd)           polls the mirror (~3 min), renders kustomize/overlays/dev
       │                              Application incident-platform-dev (gitops/application.yaml)
       │                              syncPolicy: automated { prune: true, selfHeal: true }
       ▼
  kubernetes API ─► namespace app     desired state applied; drift is reverted automatically
```

Images in the lab are built locally and side-loaded (`kind load docker-image incident-api:1.0.0 --name lab`);
there is no external registry in the loop. In a real deployment the CI lane pushes a SHA-tagged
image and the tag bump is committed to the overlay — same loop, one extra hop.

## Control loops

Everything above is a small set of control loops — each one measures observed state and closes
the gap toward declared state. Knowing which loop owns a field is 80% of platform debugging.

```
                ┌─────────────────────────────────────────────────────────────┐
                │                  reconciliation everywhere                  │
                └─────────────────────────────────────────────────────────────┘

 desired state                 controller                     observed state
 ─────────────                 ──────────                     ──────────────

 Deployment spec  ──►  Deployment/ReplicaSet controllers  ──►  running pods
                        (kube-controller-manager)

 replicas + metrics  ◄──  HPA (60% CPU, min 2 / max 5)    ◄──  metrics-server → kubelet stats
        ▲                     scales deploy/api
        └── only replicas: if git also pins replicas, these two loops fight
            (fix: remove replicas from git or Argo CD ignoreDifferences)

 git repo (mirror)  ──►  Argo CD application controller   ──►  live objects in ns app
        ▲                    prune + selfHeal
        └── drift (kubectl edit, manual scale-to-0) is reverted on the next sync

 VirtualService / DestinationRule / PeerAuthentication
                        ──►  istiod  ──► xDS push  ──►  every envoy sidecar + gateway
                             (traffic split, mTLS, authz converge in seconds)

 scrape config          ──►  prometheus-operator           ──►  live Prometheus config
 (ServiceMonitor,             renders+reloads from CRDs
  PrometheusRule)

 alerts                 ──►  Prometheus  ──►  Alertmanager ──►  notification
 (5xx rate, p95, restarts,        evaluates every interval
  replicas, inference errors)
```

Field-ownership cheatsheet for this repo:

| Field | Owning loop | Don't touch via |
|---|---|---|
| pod count of `api` | HPA (when enabled) | git `replicas:`, `kubectl scale` |
| cluster objects in `app` | Argo CD (selfHeal) | `kubectl edit` / ad-hoc apply |
| traffic split v1/v2 | Istio VirtualService | scaling either Deployment |
| envoy behavior per pod | istiod xDS | pod annotations by hand |
| who may talk to postgres | NetworkPolicy controller (kindnet) | — |
| namespace guardrails (`lab-infra`) | Terraform | kubectl; fix = `terraform apply` |

## Failure drills as verification

`failures/` contains five scripted break/fix scenarios (wrong-image, crashloop, bad-probe,
wrong-selector, oom) plus the diagnosis protocol, and `LAB_*` env toggles (broken readiness, slow DB, inference failure) let you inject faults to prove the
alerts in `observability/prometheus/alert-rules.yaml` actually fire.
