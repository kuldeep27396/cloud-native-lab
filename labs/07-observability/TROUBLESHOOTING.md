# 07 — Observability: troubleshooting

## Case 1 — Grafana dashboard ConfigMap loaded but dashboard doesn't show up

**Diagnostic path**

```bash
kubectl -n monitoring get configmap lab-grafana-dashboards --show-labels
kubectl -n monitoring describe configmap lab-grafana-dashboards | grep -E 'Name|Labels|app.json'
kubectl -n monitoring get pods -l app.kubernetes.io/name=grafana
kubectl -n monitoring logs deploy/monitoring-grafana -c grafana-sc-dashboard --tail=20
```

**Root cause.** The ConfigMap lacks the label the sidecar watches
(`grafana_dashboard=1`), or the sidecar crashed and the dashboard folder is
empty. `scripts/monitoring-setup.sh` applies the label; if you created it
manually you must add it.

## Case 2 — Prometheus shows the api target down but the api is healthy

**Diagnostic path**

```bash
kubectl -n monitoring describe servicemonitor incident-api
kubectl -n monitoring get servicemonitor incident-api -o jsonpath='{.spec.selector}'
kubectl -n app get svc api --show-labels
kubectl -n app get pod -l app=api --show-labels
curl http://localhost:8080/metrics | head
```

**Root cause.** ServiceMonitor selectors match on Service labels, not pod
labels — `app: api` Service is fine; `app: api-v1` in a later module is not.
Also check the ServiceMonitor's `namespaceSelector` picks `app`. The
ServiceMonitor in this repo has `release: monitoring` — that must match the
Prometheus chart's `serviceMonitorSelector` release label for pick-up.

## Case 3 — `HighHttp5xxRate` fires but the alert says nothing useful

**Diagnostic path**

```bash
curl -s http://localhost:9090/api/v1/alerts | python3 -m json.tool | head -20
kubectl -n app logs deploy/api --tail=20
kubectl -n app get pods -l app=api
```

**Root cause.** The alert tells you the symptom (5xx > 5%) but not the cause —
that's by design. The drill is to follow it to logs/pods/traces and identify the
actual root cause (`postgres` scaled to 0 in module 07 step 4). Don't add
pod-specific labels to make the alert richer; aggregates by design.

## Case 4 — No data in Prometheus at all: `No datapoints found`

**Diagnostic path**

```bash
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
curl http://localhost:9090/api/v1/targets | python3 -m json.tool | grep -A5 'http://api'
kubectl -n app get endpoints api
kubectl -n app get svc/api -o yaml | grep -E 'port:|targetPort:'
```

**Root cause.** The scrape job doesn't match. Check the ServiceMonitor's label
selector, namespace selector, and — the most common bug — the ServiceMonitor's
`release: monitoring` label not matching the Prometheus Helm release name.
The chart's default is `serviceMonitorSelectorNilUsesHelmValues: false`, so
only monitors with `release: monitoring` are selected.

## Case 5 — `kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80` works then drops

**Diagnostic path**

```bash
ps aux | grep 'kubectl port-forward' | grep -v grep
kubectl -n monitoring logs -f deploy/monitoring-grafana --tail=5
```

**Root cause.** The port-forward process died (closed terminal, network glitch,
or the Grafana pod restarted). Restart the command — the port-forward doesn't
fail permanently. This is the #1 reason "my dashboard is down" in a local lab.

## Case 6 — Alertmanager shows the alert as Pending and never Firing

**Diagnostic path**

```bash
curl -s http://localhost:9090/api/v1/alerts | python3 -m json.tool | head -20
kubectl -n monitoring logs -l app.kubernetes.io/name=alertmanager --tail=10
kubectl -n monitoring get prometheusrules incident-platform -o yaml | grep -B2 -A5 'for:'
```

**Root cause.** The rule has `for: 2m` (or similar) and the adverse condition
didn't persist the full window. Check the evaluation interval history in the
Dashboards → Rules view: the alert stays PENDING until the eval window elapses.
Don't shorten `for:` to make the demo snappier — learn to wait.

## Case 7 — Jaeger shows no spans after setting the OTEL env

**Diagnostic path**

```bash
kubectl -n app get deploy/api -o jsonpath='{.spec.template.spec.containers[0].env}'
kubectl -n monitoring get pods -l app=jaeger
kubectl -n app logs deploy/api --tail=20 | grep -i telemetry
kubectl -n monitoring port-forward svc/jaeger 16686:16686
curl http://localhost:16686
```

**Root cause.** The env value must end in the OTLP HTTP path on the Jaeger
service — check it's `http://jaeger.monitoring:4318`, not
`http://localhost:4318`. Also: `app/main.py` only enables tracing when
`OTEL_EXPORTER_OTLP_ENDPOINT` is non-empty; a missing env var silently
disables export, no startup error.

## Case 8 — Alert rule never evaluates

**Diagnostic path**

```bash
kubectl -n monitoring get prometheusrules incident-platform
kubectl -n monitoring logs prometheus-monitoring-kube-prometheus-prometheus-0 -c prometheus --tail=20
```

**Root cause.** The PrometheusRule was applied to the wrong namespace (all
rules must be in the namespace where the Prometheus Helm release runs —
`monitoring` here), or the labels on the rule don't match the chart's
`ruleSelector`. Our `alert-rules.yaml` sets `release: monitoring` — which must
match the Prometheus chart release name.
