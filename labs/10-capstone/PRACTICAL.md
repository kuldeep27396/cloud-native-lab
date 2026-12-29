# 10 — Capstone: practical lab

[Course](../README.md) / [10 · Incident response](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereq: modules 02, 07, 08 healthy. `make monitoring-up` + `make istio-up` +
`make istio-baseline` all done; `make deploy` since module 02.

## 1. Seed the drill

Apply the canary with v2 carrying the defect:

```bash
kubectl -n app set env deploy/api-v2 LAB_INFERENCE_FAIL=1
kubectl -n app rollout status deploy/api-v2
make canary-90-10
```

**Predict:** with 10% going to v2, what fraction of requests should 503? (10%,
assuming requests evenly reach either version; our v2 defect is universal.)

## 2. Confirm the page

```bash
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090 &
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-alertmanager 9093:9093 &
```

Generate traffic through the gateway and watch:

```bash
for i in $(seq 1 300); do curl -s -o /dev/null -w '%{http_code} ' http://localhost/version; done; echo
```

~30 of those 300 are 503s. Now:

```bash
curl -s http://localhost:9090/api/v1/alerts | python3 -c 'import sys,json;print([a["labels"] for a in json.load(sys.stdin)["data"]["alerts"]])'
```

```text
~[{'alertname': 'HighHttp5xxRate', 'severity': 'critical'}]
```

Also on Alertmanager (`http://localhost:9093`).

**Predict:** is the whole app failing, or one subset? Check which pods got the
traffic:

```bash
kubectl -n app get pods -l app=api --show-labels
kubectl -n app logs deploy/api-v2 --tail=3
kubectl -n app logs deploy/api-v1 --tail=3
```

v2 is logging the flag's 503s; v1 is quiet. Grafana tells you the symptom;
the pod selection tells you *which* pods carry it.

## 3. Mitigate immediately — the correct lever

```bash
make istio-reset
for i in $(seq 1 50); do curl -s -o /dev/null -w '%{http_code} ' http://localhost/version; done; echo
```

```text
~200 200 200 200 200 ...
```

The service is healthy again — **not because you fixed the root cause**, but
because you got it off the blast radius. That's mitigation done right.

## 4. Permanently fix it in Git

**Predict:** if you fixed this with `kubectl set env deploy/api-v2
LAB_INFERENCE_FAIL=0` instead of a manifest change, what would Argo's
self-heal (where deployed) do to your fix? Revert it — the cluster must match
git, not your terminal.

Do not `kubectl set env` the deployment and call it a day. The right path is:

1. Edit the manifest that brought the broken version in
   (`istio/versions-v2.yaml` — or the Helm/Kustomize source it came from).
2. Commit + push through whatever flow owns these manifests (module 06's
   GitOps if that's your drill setup).
3. Slowly re-introduce the canary only after the flag is out of the source.

While testing, your runbook step is: set `LAB_INFERENCE_FAIL` to nothing by
removing it from the environment — but the *fix* is to merge the YAML change
that keeps it absent forever.

## 5. Write it up

Fill `labs/10-capstone/incident-report.md` (open `labs/10-capstone/incident-report-template.md` if it doesn't exist yet — copy the template below).

## 6. Solo queue — six scenarios, no help

```bash
# for each of these, spend max 15 minutes, write down root cause, then recover
make break SCN=wrong-image
make break SCN=crashloop
make break SCN=bad-probe
make break SCN=wrong-selector
make break SCN=oom
```

Then the two from modules 08–09 you know best: run `make canary-90-10`, read
the distribution, then deliberately re-enable `LAB_INFERENCE_FAIL=1` on v2 and
watch what fires in Grafana (this is not a "recovery" — it's a full drill of
the canary + inference interplay).

**Rules for solo queue:** do not open the YAML first, do not edit kube objects
besides what's asked, write the root cause before running `recover.sh`.

## Done when

- [ ] The seeded drill fired `HighHttp5xxRate` and you traced which subset's
      pods produced the 503s without guessing.
- [ ] `make istio-reset` restored 200s within a minute.
- [ ] You wrote down the root cause, mitigation, and permanent fix separately.
- [ ] All five `failures/` scenarios solved solo.
- [ ] The "LLM fault through canary" variant was mastered, including the alert
      difference between generic 5xx and inference-specific errors.

## At work this week

Run a seeded canary on your staging cluster — whatever the proxy or ingress is —
with exactly one env-var flag like `LAB_INFERENCE_FAIL`. Make on-call run the
incident drill. Then delete the flag and watch how much faster the next real
canary goes.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 11 · Policy and secrets →](../11-policy-secrets/README.md)**
