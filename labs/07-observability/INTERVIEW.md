# 07 — Observability: interview questions

**Q: Why does Prometheus pull instead of push?**
Pull means Prometheus is authoritative for what's being monitored and when; a
slow app doesn't overwhelm the scraper, and you always know what you *expected*
to see (the target list is declarative). Push systems invert it: a flaky agent
silently stops sending and you don't know if it was quiet or broken.

Follow-ups: what does pushbuck your pull assumptions on Kubernetes?

**Q: Cardinality — what's the rule and the failure mode?**
Labels must be low-cardinality (endpoint, status), not high-cardinality
(user IDs, timestamps, full URLs). Every unique label set is a stored series;
too many series kills the DB's memory and query time. Real incident: adding
`path="/users/{id}"` without normalizing to `/users/{id}` → millions of series.

Follow-ups: what does `http_request_duration_seconds_bucket`'s labels already
do right in this repo?

**Q: Counter vs gauge vs histogram — when does each apply?**
Counter: monotonic event count, `increase()`/`rate()` over a window. Gauge:
current value (queue depth, in-flight requests, pod count). Histogram:
distribution ("how many requests took <250ms"), queried with
`histogram_quantile`. Labels (`status`, `le`) are what make the query
expressive.

Follow-ups: why does Prometheus histogram use cumulative `_bucket` series?

**Q: How do you write an error-rate alert that doesn't page on spikes?**
Use a ratio (`sum(rate(errors[5m])) / sum(rate(total[5m])) > 0.05`) and `for:`
a duration. The ratio normalizes across traffic levels; `for` tolerates one
slow scrape. This repo's `HighHttp5xxRate` does exactly that.

Follow-ups: what additional label would you add if you had per-endpoint
error budgets?

**Q: What's the role of Alertmanager?**
Receive evaluated alerts, dedupe identical ones, group related ones, silence
expected ones, route to a receiver (webhook → Slack → email → pager). It's
the "shut up and aggregate" layer; Prometheus just evaluates and fires.

Follow-ups: what does "firing but silenced" mean?

**Q: What does `sum by (le) (rate(bucket[5m]))` in `histogram_quantile` actually
do?**
`(le)` collapses every bucket's label, producing a single cumulative vector per
bucket boundary, and `rate` makes it per-second. Then `histogram_quantile(0.95, ...)`
computes the 95th percentile across all endpoints in one shot.

Follow-ups: why aggregate with `sum by (le)` instead of per-path?

**Q: How would you design the pages that map to SLO burn?**
High-severity for burn rate > 14.4× over a 1h window on a 5xx-error SLI,
warning for burn rate > 3× over 6h. Everything else stays dashboards. The lab's
`alert-rules.yaml` has the shape even if not the full math.

Follow-ups: which of the repo's existing alerts would be an SLO-worthy page?

**Q: What does the Grafana sidecar provisioner buy a platform team?**
Dashboards as code in a shared repo: apps write JSONs, label the ConfigMaps
`grafana_dashboard=1`, the sidecar slurps them into a shared Grafana. No humans
with Grafana admin, no "dashboard exists on my laptop," drift-proof.

Follow-ups: which parts of `scripts/monitoring-setup.sh` implement that?

**Q: What does the app's `/metrics` endpoint have to defend?**
Cardinality (don't emit a new series per request ID) and correctness (`path`
already templated here so a "/incidents/3" hit still looks like `/incidents`).
This repo's `main.py` groups endpoint counts by the route's path template —
the difference between a 50-series metric and a 500M-series one.

Follow-ups: what's the worst realistic cardinality trap your company's metric
exporter could hit?

**Q: How would you instrument for TTFT and tokens/s on a model serving pod?**
Histogram/percentile for TTFT (`time-to-first-token`) on one label like `model`;
gauge for current tokens/s; counter for total tokens generated. A single
`histogram_quantile` query over those gives you p95/p99 latency per model —
the only number a GPU planning meeting needs.

Follow-ups: why is `tokens/s` a gauge and not a counter?

**Q: What does the pull model buy you over agent-based monitoring when there's no Prometheus yet?**
Diagnosable states: at any point you can `curl /metrics` locally and see the
raw text the scraper would see. No guessing "did the agent get the config?" —
the app either serves the endpoint or it doesn't.

Follow-ups: what's the cheapest health-check endpoint to add to a new service?
