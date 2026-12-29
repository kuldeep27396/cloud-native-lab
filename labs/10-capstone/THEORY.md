# 10 — Capstone: the full incident drill

[Course](../README.md) / [10 · Incident response](README.md) / **1 of 3 · Theory**

## What this module actually is

Nothing new to learn — everything to combine. The previous nine modules each
gave you one muscle (build, deploy, network, secure, package, ship, observe,
route, infer). Real incidents stress all of them simultaneously. This module
simulates a realistic release-gone-wrong and grades you on investigation order,
not on knowing the answer.

The drill below is seeded, then solved, then templated. After it, a queue of six
unsupervised scenarios uses the same repo machinery — `failures/*.yaml` and
`istio/traffic-management/` — without any hand-holding.

## The scenario (as your on-call receives it)

> At 14:05 the platform team promoted a new api version to 10% of traffic through
> the Istio gateway. By 14:08 the 5xx alert started paging.

Concretely, the seeded release is `api-v2` carrying the flag
`LAB_INFERENCE_FAIL=1` (a lab-only env exported by `app/config.py`): any
`/incidents/{id}/summary` call routed to a v2 pod returns
`503 inference disabled by LAB_INFERENCE_FAIL`. Traffic weight is 90/10 via
`istio/traffic-management/canary.yaml`.

Why this is realistic: the defect is a config flag that escaped staging, not a
bug in code. The "fix" is organizational (roll back the weight, then remove the
flag through git) because a panic "edit the broken pod" fixes nothing durably.

## Investigation order (the graded habit)

1. **Grafana / Prometheus first** — which alert, which metric, since when.
   `HighHttp5xxRate` fires when >5% of requests fail for 2m. Is the failure on
   every path or one path?
2. **Pods** — are they Running, Ready, recently restarted? Anything OOMKilled?
3. **Logs** — only after you know *which* pods to look at. Filter by label, by
   version, by time.
4. **Decide: app fault vs traffic fault** — is the app erroring, or is the
   routing wrong? This is the fork in the road this drill is designed to teach.
5. **Mitigate fast, correctly** — a weight change (`make istio-reset`) in
   seconds; the *cause* fix via Git afterwards.
6. **Write it up** — the incident report below.

Wrong-order red flags this drill will punish: reading pod logs before knowing
which pods serve the failing traffic; rolling pods hoping for the best; and
"let's delete the broken thing in kubectl" as a permanent fix when Argo CD or
a Deployment owns it.

## Where each past module plugs in

- 02: pods/Deployments they're suspecting (`api-v2` is a pod-label, not a
  mystery).
- 03: endpoints/DNS (is traffic actually reaching v2 pods per the
  DestinationRule subsets?).
- 04: probes (did readiness "pass" because it checked the wrong path?).
- 05: the chart/overlay the release came through — what changed?
- 06: GitOps self-heal – if you manually delete `api-v2` while Argo still
  wants it, it comes back. Fixed via git or it stays broken.
- 07: which alert fired and why; where's the dashboard evidence.
- 08: `VirtualService` weights are the actual switch; `make istio-reset` is
  the rollback.
- 09: `LAB_INFERENCE_FAIL` simulates inference being "up" yet answered with a
  503 class; the alert doesn't have a model label to tell you "it's the LLM" —
  you infer that from the 503 cluster.

## Vocabulary

- **Seeded incident** — a deliberately-planted fault for training; identical
  mechanics to a real one.
- **Blast radius** — the 10% traffic subset exposed to the broken version.
- **Mitigation vs fix** — restore service vs remove the cause. Do them in
  that order.
- **Rollback lever** — the cheapest action that restores previous known-good
  state (here: weights to 100/0).
- **Incident report** — timeline, impact, root cause, contributing factors,
  action items.
- **Postmortem** — the blameless review of that report.
- **Runbook** — the codified "when X pages, do Y" doc this drill writes one of.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
