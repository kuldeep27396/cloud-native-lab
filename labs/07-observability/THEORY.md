# 07 — Observability: Prometheus, Grafana, alerting, traces

[Course](../README.md) / [07 · Observability](README.md) / **1 of 3 · Theory**

## The problem this solves

A pod restarts and you find out in the morning stand-up. Latency triples after
a deploy and nobody can say when it started. You grep logs across 40 pods and
reconstruct the incident from fragments. Monitoring-bolted-on-afterwards gives
you uptime checks and "server seems slow" — nothing that answers *which
endpoint, since when, for which version.*

The Prometheus model fixes this at the source: the app exposes **metrics**
as text at `/metrics`, a scraper samples them on a schedule, and everything
downstream — dashboards, alert rules, ad-hoc queries — works on a queryable
time-series database. `app/main.py` already does it:
`http_requests_total{method,path,status}`, `http_request_duration_seconds_bucket`,
`llm_requests_total{result="error"}`.

## How it works internally

**Pull model.** Prometheus is configured to scrape targets (`:8080/metrics`
every 15s in this repo's `ServiceMonitor`). It stores scraped samples as
time series: `name{labels}=value @ timestamp`. Apps only emit; they never push.

**Series cardinality.** Labels make series. `user_id=12345` on a request counter
creates one series *per user* — this is the classic cardinality bomb: the
database is sized by number of unique label combinations. Keep labels small
and enumerable (method, path template, status). Never put IDs in labels.

**Query + alerting.** PromQL evaluates expressions over time at evaluation
instant. Recording/alerting rules are PromQL evaluated on a schedule; alerts
with `for:` that stay true become `FIRING` and are sent to Alertmanager.
This repo's `observability/prometheus/alert-rules.yaml` has `HighHttp5xxRate`
(>5% 5xx for 2m), `HighP95Latency` (>500ms for 3m), and
`ApiReplicasUnavailable` + `InferenceUnavailable`.

**Dashboarding.** Grafana connects to Prometheus as a data source. Our repo
provisions dashboards via a ConfigMap labeled `grafana_dashboard: 1` mounted
into the Grafana pod by the sidecar — the exported dashboard JSON is in
`observability/grafana/dashboards/`.

**Traces.** Metrics answer "how many / how slow on average." Distributed
tracing answers "this one request, where did the time go." OpenTelemetry
sends OTLP spans; Jaeger UI (this repo's `observability/opentelemetry/jaeger.yaml`)
renders the span tree. `OTEL_EXPORTER_OTLP_ENDPOINT` is the single env var
that flips it on.

```
        app  http_requests_total{path="/incidents",status="500"}
        app  http_request_duration_seconds_bucket{le="0.25"}
                │  scrape 15s
                ▼
        Prometheus  ─►  Alertmanager ─► (webhook not configured: UI only)
                │
        Grafana   dashboards (ConfigMap: grafana_dashboard=1)
                ▲
        Jaeger  ◄── app emits OTLP spans to jaeger:4318
```

## How this maps to the repo and to a platform team

`scripts/monitoring-setup.sh` is the one-command install: kube-prometheus-stack
via Helm, plus the repo's `service-monitor-app.yaml` (scrapes the api),
`alert-rules.yaml` (group of 5 rules), and a Grafana dashboard ConfigMap.
The workflows are "install, explore, query in the UI, make the alert fire,
confirm Alertmanager sees it."

At a company, the platform team runs the operators, the Grafana instance, the
Alertmanager receivers, and the SLO dashboards. App teams add `ServiceMonitor`s,
alerts, and dashboard JSONs to the shared instance. The repo's "one more label
sidecar" pattern is exactly how internal platforms scale dashboards without
handing out Grafana admin.

## Vocabulary

- **Scrape / pull** — Prometheus polls targets; no out-of-band agents.
- **Counter** — monotonic metric (`http_requests_total`).
- **Gauge** — up/down metric (queue depth, in-flight requests).
- **Histogram** — cumulative buckets + count (`_bucket{le=…}`); use
  `histogram_quantile` for percentiles.
- **Summary** — client-side percentiles; don't use for percentile alerts.
- **Label / series cardinality** — label combinations that create series;
  keep them low and enumerable.
- **rate()** — per-second derivative over a range window.
- **Recording rule** — precomputed PromQL; alert rule is a rule that pages.
- **ALERT / FIRING / PENDING** — Alertmanager lifecycle states.
- **Alertmanager** — dedupes, groups, silences, routes alerts to receivers.
- **SLO / SLI** — service-level objective (e.g. 99.9% 5xx-free) and its
  indicator metric.
- **PromQL operators** — `sum by()`, `histogram_quantile()`, `rate()`,
  `increase()`.
- **ServiceMonitor** — the chart CRD that tells Prometheus what to scrape.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
