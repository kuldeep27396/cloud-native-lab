# Curated resources — free, matched to the course

Ordered by when to open them. Everything here is free and load-bearing; no list-padding.

## Labs 01 — Linux & Docker

- **Docker multi-stage builds** — https://docs.docker.com/build/building/multi-stage/
  Read before running `make docker-build`; explains why the optimized image beats Dockerfile.basic.
- **docker compose file reference (depends_on/healthcheck)** — https://docs.docker.com/reference/compose-file/
  The one spec to keep open while editing `docker/compose.yaml`.

## Labs 02–04 — Kubernetes

- **Kubernetes concepts (main docs)** — https://kubernetes.io/docs/concepts/
  The reference for everything in labs 02–04; read "Workloads" and "Cluster Architecture" first.
- **Liveness, readiness, startup probes** — https://kubernetes.io/docs/tasks/configure-pod-container/configure-liveness-readiness-startup-probes/
  Read before the `bad-probe` failure drill; the three-probe distinction is a required interview answer.
- **Horizontal Pod Autoscaling** — https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/
  Read before enabling the HPA in `kubernetes/scheduling/hpa.yaml`; note why requests must be set.
- **Services & networking concepts** — https://kubernetes.io/docs/concepts/services-networking/
  Service types, DNS, EndpointSlices — the theory behind the `wrong-selector` drill.
- **NetworkPolicies** — https://kubernetes.io/docs/concepts/services-networking/network-policies/
  Read right before applying `kubernetes/security/network-policy.yaml`; additive-whitelist semantics trip everyone once.

## Labs 05 — Helm & Kustomize

- **Helm chart template guide** — https://helm.sh/docs/chart_template_guide/
  Read while dissecting `helm/incident-platform/templates/`; it explains `_helpers.tpl` and values precedence.
- **Kustomize docs (kubectl docs site)** — https://kubectl.docs.kubernetes.io/
  Read before editing `kustomize/overlays/`; the "guides" section shows strategic-merge vs JSON6902 patches.

## Labs 06 — Terraform

- **Terraform kubernetes provider tutorial** — https://developer.hashicorp.com/terraform/tutorials/kubernetes/kubernetes-provider
  Read before `terraform-test`; it mirrors exactly what `terraform/local/` does with a kind cluster.
- **Terraform language docs (state, plan, drift)** — https://developer.hashicorp.com/terraform/language
  Reference while reasoning about `plan -detailed-exitcode` in `scripts/verify.sh`.

## Labs 07 — CI/CD & GitOps

- **Argo CD docs** — https://argo-cd.readthedocs.io/
  Read the "core concepts" page before `make gitops-up`; the rest as needed per field in `gitops/application.yaml`.
- **CNCF 2025 Argo CD end-user survey (Jul 2025)** — https://cncf.io/announcements/2025/07/24/cncf-end-user-survey-finds-argo-cd-as-majority-adopted-gitops-solution-for-kubernetes
  Read after finishing labs/07 — hard adoption numbers to cite when someone asks "is GitOps real?" (~60% of surveyed Kubernetes clusters run Argo CD).
- **CNCF platform-engineering maturity model** — https://tag-app-delivery.cncf.io/whitepapers/platform-eng-maturity-model/
  Read at the start of week 4; use it to self-score the platform this repo builds before the final project.

## Labs 08 — Observability

- **kube-prometheus-stack chart** — https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack
  The chart behind `monitoring-up`; read the values README alongside `observability/prometheus/values.yaml`.
- **prometheus-operator docs** — https://prometheus-operator.dev/
  Read before writing a ServiceMonitor/PrometheusRule; the label-selector semantics (why `release: monitoring`) live here.
- **promtool unit testing rules** — https://prometheus.io/docs/prometheus/latest/configuration/unit_testing_rules/
  Read when turning `alert-rules.yaml` into tested rules; `promtool test rules` is an interview-friendly habit.
- **Grafana provisioning** — https://grafana.com/docs/grafana/latest/administration/provisioning/
  Explains the dashboard sidecar/ConfigMap pattern this repo uses for `observability/grafana/dashboards/`.
- **OpenTelemetry Python getting started** — https://opentelemetry.io/docs/languages/python/getting-started/
  Read before enabling `OTEL_EXPORTER_OTLP_ENDPOINT` and looking at traces in Jaeger.

## Labs 09 — Istio

- **Istio getting started** — https://istio.io/latest/docs/setup/getting-started/
  The upstream counterpart to `scripts/istio-setup.sh`.
- **Istio traffic shifting (canary)** — https://istio.io/latest/docs/tasks/traffic-management/traffic-shifting/
  Read before `make canary-90-10`; it is the same VirtualService/weights pattern, upstream-flavored.
- **Istio mTLS migration** — https://istio.io/latest/docs/tasks/security/authentication/mtls-migration/
  Read before `make mtls-strict`; PERMISSIVE → STRICT without an outage is the whole exercise.
- **Istio Gateway API support** — https://istio.io/latest/docs/tasks/traffic-management/ingress/gateway-api/
  Read after the classic Gateway/VirtualService labs; Gateway API is where upstream is heading.
- **KillerCoda Istio playground** — https://killercoda.com/istio
  Free browser-based Istio cluster; use to repeat the canary/mTLS labs without touching your kind cluster.
- **Solo.io ambient mesh labs (Academy)** — https://academy.solo.io/
  Free ambient-mesh (sidecar-less Istio) courses; read after the sidecar labs to know the alternative.

## Labs 10 — AI inference

- **KServe docs** — https://kserve.github.io/website/
  Read after the hand-rolled inference Deployment; KServe is the production-grade version of the same pattern.
- **vLLM docs** — https://docs.vllm.ai/
  Read when discussing GPU serving, continuous batching, and why llama.cpp is the CPU-lab stand-in.
- **KEDA docs** — https://keda.sh/docs/
  Event-driven autoscaling (queue depth, custom metrics, scale-to-zero); read when designing inference scaling.

## Sandboxes (no local cluster needed)

- **KillerCoda** — https://killercoda.com/
  Free browser Kubernetes/Linux sandboxes; use when the 6 GB colima VM is busy or broken.
- **iximiuz Labs K3s playground** — https://labs.iximiuz.com/playgrounds/k3s
  Free multi-node K3s sandbox; good for redoing scheduling/netpol drills outside kind.
- **Grafana Play** — https://play.grafana.com/
  Live Grafana with real dashboards; use to study dashboard conventions before writing `observability/grafana/dashboards/*.json`.
