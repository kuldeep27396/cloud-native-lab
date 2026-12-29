# 07 — Observability: practical lab

[Course](../README.md) / [07 · Observability](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereq: app deployed and healthy (`make deploy` from module 02).

## 1. Install the monitoring stack

```bash
make monitoring-up
```

```text
~Release "monitoring" does not exist. Installing it now.
~deployment.apps/monitoring-grafana condition met
~statefulset "prometheus-monitoring-kube-prometheus-prometheus" condition met
~configmap/lab-grafana-dashboards labeled
~  Grafana:   kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80 (admin/admin)
```

Port-forward Prometheus, Grafana, and Alertmanager in three terminals:

```bash
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-alertmanager 9093:9093
```

## 2. Explore Grafana dashboards

Grafana is `admin/admin`. The bundled app and AI dashboards loaded from the
ConfigMap. Navigate to **Dashboards → app**. Predict which panel shows
`http_requests_total` and which shows `http_request_duration_seconds`.

Then look at the built-in Kubernetes dashboards the stack ships out of the box
(`Kubernetes / Compute Resources / Cluster`). These are why you install the
stack rather than building it.

## 3. Write the three PromQL queries

Prometheus at `http://localhost:9090`, query bar:

**Predict:** which one returns "requests per second" vs "error rate" vs
"latency percentile"?

```promql
sum(rate(http_requests_total{status=~"5.."}[5m])) / sum(rate(http_requests_total[5m]))
histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket[5m])))
sum(rate(llm_requests_total{result="error"}[5m]))
```

For the rps query, generate some traffic first:

```bash
for i in $(seq 1 100); do curl -s -o /dev/null http://localhost:8080/healthz; done
```

## 4. Make the alert fire

`HighHttp5xxRate` needs >5% 5xx for 2m. Break the api's data dependency:

```bash
kubectl -n app scale statefulset/postgres --replicas=0
for i in $(seq 1 200); do
  curl -s -o /dev/null -X POST http://localhost:8080/incidents \
    -H 'content-type: application/json' -d "{\"title\":\"drill $i\"}"
done
```

```text
~<(POST /incidents returns 500s)>
```

Wait ~3 minutes, then check:

```bash
curl -s http://localhost:9090/api/v1/alerts | python3 -m json.tool | grep -A3 state | head
```

```text
~"state": "firing",
~"labels": { "alertname": "HighHttp5xxRate" }
```

Alertmanager's UI (`http://localhost:9093/#/alerts`) shows it routing:

```bash
curl -s http://localhost:9093/api/v2/alerts | python3 -m json.tool | grep -E 'alertname|status' | head
```

```text
~"alertname": "HighHttp5xxRate",
~"state": "active"
```

**Predict:** why does the alert message not mention *why* it's 5xx? (The alert
measures the *symptom* — the cause lives in logs/traces.)

Restore: `kubectl -n app scale statefulset/postgres --replicas=1` and watch the
alert fall back to INACTIVE.

## 5. Jaeger via OpenTelemetry

```bash
kubectl apply -f observability/opentelemetry/jaeger.yaml
kubectl -n monitoring port-forward svc/jaeger 16686:16686
kubectl -n app patch deploy/api --type json -p='[{"op":"add","path":"/spec/template/spec/containers/0/env/-","value":{"name":"OTEL_EXPORTER_OTLP_ENDPOINT","value":"http://jaeger.monitoring:4318"}}]'
kubectl -n app rollout status deploy/api
```

**Predict:** which API route now shows a span tree in Jaeger? (Any — `main.py`
exports OTLP whenever the env var is set. Click into `/incidents` and look at
the Postgres span.)

## 6. One command check

```bash
make monitoring-test
```

```text
~PASS prometheus sts
~PASS prom /api up
~PASS rules loaded
~PASS servicemonitor
```

## Done when

- [ ] You ran each of the three queries in Prometheus UI.
- [ ] `HighHttp5xxRate` transitioned to firing, shown in both Prometheus and Alertmanager.
- [ ] Jaeger showed spans after the OTEL env var was set.
- [ ] You describe why `user_id` is a bad label in one sentence.

## At work this week

Add a `ServiceMonitor` for a service that currently has none. Set up one
`alertname` on your team's PromQL `error rate > 1% for 5m` and watch it for a
day before you page on it. You learn more from one near-miss than from a week
of green dashboards.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 08 · Istio →](../08-istio/README.md)**
