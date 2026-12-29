# STATUS — module verification board

Legend for **Verified**: evidence-backed claim only. Anything not proven by an executed
check is marked `pending live verification sweep`. Rule for updates: a row earns a stronger
claim only by pointing at the command that proved it.

| Module | Files | Verified | Notes |
|---|---|---|---|
| app | 7 | unit-tested (8 passed) | FastAPI incident API on :8080: `/healthz`, `/readyz`, `/metrics`, LLM summaries |
| tests | 2 | unit-tested (8 passed) | pytest suite; runs against sqlite via `make test` |
| docker | 4 | pending live verification sweep | `Dockerfile` (multi-stage) vs `Dockerfile.basic`; `compose.yaml` (+`compose.ai.yaml`) |
| kubernetes manifests | — | core tested on kind | `make verify` — 8 checks; additional exercises pending |
| helm | 10 | pending live verification sweep | `helm/incident-platform` chart; dev/prod values; lint+template run in CI |
| kustomize | 5 | `make kustomize-test` passed | dev, staging, prod and oci-micro |
| terraform | 4 | pending live verification sweep | `terraform/local`: `lab-infra` namespace + ResourceQuota + LimitRange |
| gitops | — | OCI synced and healthy | `kubectl -n argocd get application incident-platform-prod` and completed `db-init`; local mirror pending |
| observability | 6 | pending live verification sweep | kube-prometheus-stack values, alert rules, ServiceMonitor, 2 Grafana dashboards, Jaeger |
| istio | 10 | pending live verification sweep | gateway, traffic management (canary 90/10, fault injection, timeout), mTLS STRICT + authz, v1/v2 workloads |
| ai-platform | 6 | pending live verification sweep | llama.cpp + Qwen2.5-0.5B-Instruct GGUF Q4_K_M (SHA256-verified), deployment, benchmark, evaluation |
| oracle | — | two nodes Ready; HTTPS and password checks passed | `kubectl --kubeconfig ~/.kube/oci-k3s get nodes` and `AGENT_IP=<worker-ip> scripts/verify-oci-caddy.sh` |
| scripts | — | partial | Check your context before each local lab |
| failures | 6 | pending live verification sweep | 5 break/fix drills: wrong-image, crashloop, bad-probe, wrong-selector, oom |
| [labs](../labs/README.md) | 68 | exercises partially tested | 11 modules with theory, 55 MCQs and practicals |
| interview | 4 | numbered Q1–Q170 | questions.md, questions-policy-secrets.md, scenarios.md, cheatsheet.md |
| docs | 4 | pending live verification sweep | architecture.md, glossary.md, resources.md, this file |
| .github/workflows | 2 | [CI](https://github.com/kuldeep27396/cloud-native-lab/actions/runs/52486371838) and [deploy](https://github.com/kuldeep27396/cloud-native-lab/actions/runs/52486371886) passed | pytest, Docker, Helm, Kustomize, GHCR and manifest bump |

Last updated: 2026-12-29.
