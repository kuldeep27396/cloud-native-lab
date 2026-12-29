# 07 · Observability — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. The API exposes `/metrics`, but Prometheus has no target for it. What should you check first?

- **A.** The Grafana panel color
- **B.** ServiceMonitor discovery, Service labels and the selected port
- **C.** The alert notification text
- **D.** The PostgreSQL volume size

<details>
<summary>Check answer 1</summary>

**B.** A reachable metrics endpoint still needs a matching scrape configuration. Check that Prometheus discovers the monitor and that the monitor selects the intended Service.

</details>

## 2. Which request label is most likely to produce unbounded time-series growth?

- **A.** Status code
- **B.** An individual incident ID
- **C.** A fixed route template
- **D.** HTTP method

<details>
<summary>Check answer 2</summary>

**B.** Each unique combination of labels creates a series. Keep the route template as a label and put individual IDs in logs or traces.

</details>

## 3. Which PromQL expression estimates requests per second from the request counter over five minutes?

- **A.** `max(http_requests_total)`
- **B.** `sum(rate(http_requests_total[5m]))`
- **C.** `sum(http_requests_total)`
- **D.** `count(http_requests_total)`

<details>
<summary>Check answer 3</summary>

**B.** `rate` estimates per-second counter growth and handles resets. Sum the per-series rates to get the total.

</details>

## 4. The 5xx alert has `for: 2m`. Its expression stays true for 45 seconds and then clears. What happens?

- **A.** It returns to inactive before firing
- **B.** It fires exactly two minutes later
- **C.** It restarts the API
- **D.** It fires immediately

<details>
<summary>Check answer 4</summary>

**A.** The expression must remain true across evaluations for the configured duration. The query’s lookback window and this pending period serve different purposes.

</details>

## 5. One summary request took eight seconds. Which view best shows how that time was split between instrumented operations?

- **A.** A trace with timed spans
- **B.** The total request count
- **C.** A list of Helm releases
- **D.** The number of replicas

<details>
<summary>Check answer 5</summary>

**A.** A trace connects the spans of one request. Aggregate latency metrics reveal trends but do not reconstruct that particular request.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
