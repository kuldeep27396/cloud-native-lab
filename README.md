# cloud-native-lab

One repo to learn platform engineering hands-on: Docker → Kubernetes → Helm →
Kustomize → Terraform → GitOps → Prometheus/Grafana → Istio → AI inference —
always on the same small incident-management app. Four weekends, ~80 exercises,
170 interview questions.

## [Start the course →](labs/README.md)

Work through 11 modules in order. Each has **Theory → 5 MCQs with explanations → Practical**.
Start with [01 · Docker](labs/01-docker/README.md), or use the [course index](labs/README.md)
to resume any step. Interview questions and troubleshooting guides are optional review.

## Quickstart

```bash
make doctor     # is everything installed and alive?
make setup      # installs tools, starts colima, creates kind cluster 'lab'
make test       # app unit tests
make docker-up  # run the app stack in compose
make deploy     # build images, load into kind, deploy the core stack
make help       # every target, grouped by module
```

For the cloud lab, see the [OCI setup and live checks](oracle/README.md) and
[push-to-deploy walkthrough](labs/06-terraform-gitops/CI-CD-DEEP-DIVE.md).

## Layout

| Path | What |
|---|---|
| `app/` | FastAPI incident API (+/metrics, probes, LLM summaries) |
| `docker/` | basic vs multi-stage Dockerfile, compose |
| `cluster/` | kind configs (3-node, 1-node) |
| `kubernetes/` | raw manifests: fundamentals, workloads, scheduling, security, policy (Gatekeeper + ESO) |
| `helm/incident-platform/` | the app as a chart (dev/prod values) |
| `kustomize/` | base + dev/staging/prod and OCI micro overlays |
| `terraform/local/` | namespace guardrails as code |
| `gitops/` | Argo CD Core watching GitHub on OCI or the local Git mirror on kind |
| `observability/` | kube-prometheus-stack values, rules, dashboards, Jaeger |
| `istio/` | gateway, traffic mgmt, canary, fault injection, mTLS |
| `ai-platform/` | llama.cpp + Qwen2.5-0.5B on CPU: manifest, benchmark, eval |
| `oracle/` | free persistent host: setup, VM creation, cost guard |
| `failures/` | 5 break/fix drills (don't read before diagnosing) |
| `scripts/` | local labs expect `kind-lab`; OCI scripts use a separate kubeconfig |
| `labs/`, `interview/`, `docs/` | the curriculum |

## Machine notes (this Mac)

- Real Docker runs on **colima** (4 CPU / 6 GB). The old `docker→podman` symlink was
  replaced by the Docker CLI; restore with `ln -sf /opt/homebrew/podman/bin/podman /opt/homebrew/bin/docker`.
- Oracle Cloud free tier hosts the persistent remote cluster — see `oracle/README.md`.
  Budget guardrail: set a **$1 budget alert** in the OCI console before creating anything.

## Status

See `docs/STATUS.md` — every module marked verified / pending / blocked with evidence.
