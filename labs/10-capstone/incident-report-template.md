# Incident report

## Summary

One paragraph: what broke, for how long, who was affected, current state.

## Timeline

| Time | Event |
|---|---|
| 14:05 | canary promoted, weight 90/10 to `api-v2` |
| 14:08 | `HighHttp5xxRate` first fires in Prometheus |
| 14:10 | on-call sees alert in Alertmanager |
| 14:14 | traffic narrowed to v2 pods via `kubectl logs deploy/api-v2` |
| 14:16 | `make istio-reset` applied; 503 rate → 0 in under a minute |
| 14:xx | root cause found: `LAB_INFERENCE_FAIL=1` on v2 |
| 14:xx | flag removed from `istio/versions-v2.yaml`, merged |

## Impact

Number of affected requests, user-visible consequences, SLO burn.

## Root cause

One sentence, stated as fact only after evidence. e.g. "A lab-only fault flag
`LAB_INFERENCE_FAIL=1` was present on the canary Deployment, causing 100% of
summary requests on v2 to return 503."

## Contributing factors

What made it worse or harder to detect (no canary analysis gate, flag not
flagged in PR review, alert threshold too loose, etc.).

## What went well / what didn't

- Alerting detected it in 3 minutes.
- Rollback lever existed (`make istio-reset`) and was fast.
- Diagnosis took X minutes because …

## Action items

| Action | Owner | Priority |
|---|---|---|
| Add CI check rejecting `LAB_*` env in production manifests | | |
| Add canary analysis step (error rate on 10% before 100%) | | |
| Write runbook: "canary 5xx → drop weight, then debug" | | |
