# 10 — Capstone: troubleshooting

## Case 1 — The drill doesn't fire any alert

**Diagnostic path**

```bash
kubectl -n app get deploy api-v2 -o jsonpath='{.spec.template.spec.containers[0].env}'
kubectl -n app get virtualservice api -o jsonpath='{.spec.http[0].route[*].weight}{"\n"}'
curl -s http://localhost/version | grep -o '2.0.0' | head -2
kubectl -n monitoring get prometheusrules incident-platform
```

**Root cause.** The flag wasn't set on api-v2 (`set env` step missed), the
canary weight wasn't applied (`virtual-service.yaml` restored 100/0 on top of
it — check which apply ran last), or the rule was lost when monitoring was
reinstalled. Verify each layer independently rather than wondering why "it
didn't work."

## Case 2 — 503s happening but alert stays inactive

**Diagnostic path**

```bash
curl -s http://localhost:9090/api/v1/alerts | python3 -m json.tool | head -10
kubectl -n app get deploy/api-v2 -o jsonpath='{.spec.template.spec.containers[0].env}'
kubectl -n app logs deploy/api-v2 --tail=5
```

**Root cause.** The 5xx share is under the 5% threshold — either your traffic
loop hits v1 more than the weight implies (sampling noise), or the 503 comes
from a different label/status combination than the rule matches
(`status=~"5.."` requires exactly the 5xx class). Also: the `for: 2m` window
hasn't elapsed.

## Case 3 — `make istio-reset` applied but 503s continue

**Diagnostic path**

```bash
kubectl -n app get virtualservice api -o yaml | grep -B3 -A8 weight
kubectl -n app get virtualservices
kubectl -n app get pods -l app=api -o jsonpath='{.items[*].metadata.labels.version}{"\n"}'
curl -s http://localhost/version | grep -o '"version":"[^"]*"'
```

**Root cause.** Two VirtualServices with the same name in different namespaces,
or the reset file itself got edited earlier in the drill. Debug what the cluster
*has*, not what you think you applied. `kubectl get virtualservices -A` shows
every copy the API knows about.

## Case 4 — Self-heal didn't bring `api-v2` back after you deleted it

**Diagnostic path**

```bash
kubectl -n argocd get applications
kubectl -n app get deploy -l app=api
kubectl -n argocd get application incident-platform-dev -o jsonpath='{.status.sync.status}{"\n"}'
```

**Root cause.** Module 06's Application only owns what
`kustomize/overlays/dev` renders — the Istio Deployments came from
`make istio-baseline`, not Argo, so self-heal doesn't apply. Them finding
this out the hard way is the point: know which controller owns each object.

## Case 5 — Even after the flag is removed, new v2 pods still 503

**Diagnostic path**

```bash
kubectl -n app rollout history deploy/api-v2
kubectl -n app get deploy/api-v2 -o jsonpath='{.spec.template.spec.containers[0].env}'
kubectl -n app get pods -l version=v2 --sort-by=.metadata.creationTimestamp
```

**Root cause.** You removed the env with `kubectl set env ... LAB_INFERENCE_FAIL-`
but pods kept the old ReplicaSet's value because the rollout didn't actually
complete — check `.status.updatedReplicas`. If you "fixed in git" but the
live cluster never got the change pushed (GitOps path), the flow broke between
git and the cluster — check Argo's sync status.

## Case 6 — Grafana shows the 5xx spike but you can't tell which path failed

**Diagnostic path**

```bash
curl -s http://localhost:9090/api/v1/query?query='sum%20by%20(path,status)%20(rate(http_requests_total%7Bstatus%3D~%225..%22%7D%5B5m%5D))'
```

**Root cause.** You're looking at the aggregate. The metric already has
`path`/`status` labels; the drill's next step is `sum by (path,status)`. If the
path label shows raw IDs (`/incidents/42`) instead of the route template, the
app's metric instrumentation is doing cardinality wrong — real production issue,
worth calling out in the report.

## Case 7 — A solo-queue scenario won't recover with `make recover`

**Diagnostic path**

```bash
kubectl -n app get all -l app=wrong-selector  # whichever SCN you ran
scripts/recover.sh wrong-selector
kubectl -n app get pods -l app=selector-victim
```

**Root cause.** `recover.sh` deletes by manifest file — if you renamed/edited/
re-applied the object under a different name mid-investigation, the file no
longer matches what's in the cluster. Manually delete the leftover object and
note it in your report; silently leaking lab objects is the failure.

## Case 8 — The full drill only takes two minutes because you knew the answer

**Diagnostic path**

Self-assessment: did you follow the order, or did you skip to the flag?

**Root cause.** Knowing the seeded defect ahead of time defeats the exercise.
Reset by deleting everything (`make nuke`), re-running the setup modules
without re-reading the seeding step, and pass it with the investigation order
as the only thing you're practicing. Alternatively, run the six solo-queue
scenarios with the YAMLs unread — `failures/README.md`'s protocol is the test.
