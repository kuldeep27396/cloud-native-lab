# Whiteboard & troubleshooting scenarios

15 scenarios an interviewer will actually ask. Structure per scenario:
the prompt as asked → how to answer out loud (speaking bullets, in order) → strong-answer extras.
Speak the bullets in order; say commands out loud; draw boxes if there's a board.
Everything below maps to labs in this repo — run the failure drills before the real thing.

---

## 1. "Pods are Running, but users get 502s."

Says the interviewer: "The deployment was a success, pods are green, but customers get a 502. Fix it."

Speak it like this:
- State the model: Running ≠ Ready ≠ routed. Describe the three layers: pod health, Service endpoints, ingress path.
- Command 1: `kubectl get pods -n app` — READY column. If `0/1`, it's a probe issue.
- Command 2: `kubectl -n app get endpoints,endpointslice` — zero endpoints means readiness or selector mismatch.
- Command 3: `kubectl -n app describe pod <pod>` — look at `Readiness probe failed` events and the probe's port/path.
- Command 4: if endpoints exist, diff Service selector against pod labels: `kubectl -n app get svc api -o jsonpath='{.spec.selector}'` vs pod labels.
- Command 5: bypass layers — `kubectl -n app port-forward svc/api 8080:80`, curl; then exec a curl from inside another pod to the pod IP directly.
- Name the two classic root causes seen in this course: bad probe config (pod never becomes ready) and Service selector typo (endpoints empty).

Strong-answer extras:
- Mention checking the Ingress/Gateway layer next (in the mesh lab: `istioctl proxy-config routes` on the gateway) once Service is confirmed.
- Mention the asymmetry rule: connection refused → pod/listener; timeout → routing/policy. It shrinks the fault domain in one sentence.
- Close with prevention: endpoint count in alerts (`kube_deployment_status_replicas_unavailable` or `kube_endpoint_address_not_ready`), and e2e smoke test post-deploy.

## 2. "A worker node is NotReady."

Says the interviewer: "Alert paged: node-2 NotReady. What do you do, and how do you make this boring next time?"

Speak it like this:
- Impact first: `kubectl get pods -o wide --field-selector spec.nodeName=<node>` — what's running there. Check PDB coverage before doing anything disruptive.
- `kubectl describe node` — Conditions (Ready=False/Unknown), last heartbeat, taints. Unknown vs False means kubelet stopped reporting vs the kubelet reports a problem.
- Reachability triage: if you can SSH/console → `journalctl -u kubelet -n 200`, disk (`df -h`, `dmesg`), CNI pods. If not reachable → assume dead; the node controller taints ` NoExecute` after the eviction timeout and pods reschedule.
- Restore: cordon (`kubectl cordon`), fix or replace node, drain properly with `kubectl drain --ignore-daemonsets --delete-emptydir-data`, uncordon.
- In the lab context: on kind/colima with 4 CPU/6 GB, NotReady is usually resource exhaustion of the Docker VM — say so, it shows you know your own stack.

Strong-answer extras:
- Note pods on the dead node stay `Running` in the API until node lease times out — and StatefulSet pods don't reschedule without confirmation (force-delete risk: split-brain).
- Prevention: node-exporter alerts on memory/disk pressure before the node dies; PodDisruptionBudgets (`minAvailable: 1` here) make drain-safe by construction; control-plane vs worker separation keeps etcd unaffected.

## 3. "Roll out v2 to 5% of users. What's the rollback plan?"

Says the interviewer: "Design a canary. Tell me the config, the decision metric, and the abort procedure."

Speak it like this:
- Split deployment from release: v2 runs as a separate Deployment (`api-v2`, label `version: v2`) behind the same Service.
- Control traffic with Istio: DestinationRule subsets `v1`/`v2` by the `version` label; VirtualService weights 95/5 (this repo's `canary.yaml` does 90/10; changing a weight is one YAML apply).
- Decision metrics, stated before rollout: v2 error rate vs baseline (`sum(rate(istio_requests_total{destination_version="v2",response_code=~"5.."}[5m]))` over total), p95 delta, plus the app's own `http_requests_total{status=~"5.."}` alert not paging.
- Verification: `scripts/canary-test.sh 200` — observed split ≈ configured split within binomial noise; say "200 samples of 5% is noise-heavy" to show statistics literacy.
- Ratchet: 5 → 25 → 50 → 100, each stage with a bake window.
- Rollback: `kubectl apply -f istio/gateway/virtual-service.yaml` restores 100% v1 in seconds — no pod churn. v2 Deployment stays for debugging behind a header-matched route.

Strong-answer extras:
- Call out what canary weights do NOT protect: shared-state failures (DB migration, cache format) — those need the expand/contract pattern from scenario 6.
- Mention in-cluster alternative when there's no mesh: replica-ratio canary (9 pods v1 / 1 pod v2) and its limitation — traffic share = pod share.
- Name Argo Rollouts AnalysisTemplates as the production automation of exactly this manual flow.

## 4. "Design observability for 30 microservices."

Says the interviewer: "Sketch the monitoring stack for a 30-service platform. What do you collect, where does it live, what pages the on-call?"

Speak it like this, drawing three boxes: collection, storage/aggregation, alerting/UI:
- Metrics: every service exposes `/metrics` with RED (rate/errors/duration) in the same shape — `http_requests_total{method,path,status}`, a latency histogram — plus kube-state-metrics and node-exporter for the platform view. Scraped by Prometheus via ServiceMonitors per service (operator pattern, label-selected, as in this repo).
- Tracing: OTel SDK in each service (one-line FastAPI instrumentation, env-var endpoint) plus mesh spans if Istio; send to a collector → Jaeger/Tempo.
- Logs: stdout JSON from every service, collected per-node (Fluent Bit/Vector DaemonSet) into Loki/ELK.
- Dashboards: provisioned by ConfigMap (the repo's grafana sidecar pattern), templates per service, not hand-built.
- Alerting: PrometheusRule CRDs per team; page only on symptoms with burn-rate or error-ratio alerts (`HighHttp5xxRate`, `HighP95Latency` here); ticket-level for trends. Alertmanager routes by severity/team label.

Strong-answer extras:
- Cardinality budget as a platform rule: bounded label enums only; per-team series budgets — say the word "cardinality" early, it's the discriminator answer.
- Consistency argument: at 30 services, one standard beats any tool choice — same metric names, same dashboard layout, same alert labels; the repo pattern scales by repetition.
- Mention the long-term retention story (Thanos/Mimir remote-write) when Prometheus retention outgrows a node — 2h retention here is a lab constraint, say so.

## 5. "LLM inference latency is high and GPU spend is exploding. Give me a plan."

Says the interviewer: "The AI features are slow and the bill doubled. What do you do first?"

Speak it like this:
- Frame: measure, then tune, then buy. State your four numbers up front: tokens/sec, p50/p95 per-request latency, GPU utilization %, cost per 1k requests.
- Measure with the lab pattern: benchmark the model on the target hardware (`ai-platform/benchmark.py` on CPU here; on GPU with vLLM), find whether you're latency-bound (bad batching) or capacity-bound (utilization >80%).
- Cheap levers first: downsize the model, quantize (FP16 → 4-bit, like this lab's Q4_K_M), cache repeated prompts/summaries, move expensive paths async.
- Throughput levers: continuous batching (vLLM), KV-cache sizing, request admission control with a queue.
- Scheduling levers: autoscale on concurrency/queue depth (KEDA), not CPU; keep a warm replica floor because cold start is minutes on GPU; time-slice or MIG for dev environments.
- Guard rails: SLO on inference p95 and error rate (the repo's `InferenceUnavailable` alert is the shape); budget alerts per environment.

Strong-answer extras:
- State the asymmetry: scale-to-zero is fine for batch, wrong for user-facing inference.
- Say "the OpenAI-compatible interface is a lego brick": swap llama.cpp ↔ vLLM ↔ hosted API without touching the app — which is why the app config is a single `INFERENCE_URL`.
- Evaluation gates in CI (`evaluation.py` pattern) so a cheaper model must prove quality, not just cost.

## 6. "Zero-downtime database migration with a breaking schema change."

Says the interviewer: "You need to split `incidents` into two tables. Deploys run continuously. Design it."

Speak it like this (expand–migrate–contract, say the three words early):
- Phase 0: invariant — every deploy must run against the old AND new schema; no single-step breaking change exists.
- Phase 1 (expand): migration adds new tables/columns (additive only); app v(n+1) dual-writes or writing-new reading-old-with-fallback; backfill runs as a throttled Job (the repo's db-init Job is the mechanism shape) small-batched to avoid long row locks.
- Phase 2: verify parity with a checker Job; flip reads to new; canary 10% of the app tier with the same Istio weight pattern as scenario 3.
- Phase 3 (contract): a later release drops old columns — a separate PR, days later, after windowed observation.
- Rollback at every phase is "revert app + stop Job", never "restore a backup": backups are for corruption, not for roll-forward discipline.

Strong-answer extras:
- Call out the tooling trap: a Helm pre-upgrade hook or initContainer migration that blocks rollout on a 30-minute backfill is an outage generator — long migrations are Jobs, deploys are deploys.
- Mention logical replication / blue-green clone for the "table too big to migrate in place" case.
- Locks: `pg_stat_activity` watch during backfill; set `lock_timeout`.

## 7. "CrashLoopBackOff on a new deploy — with no logs."

Says the interviewer: "The new version crash-loops. `kubectl logs` shows nothing. Walk me to root cause."

Speak it like this:
- `kubectl logs <pod> --previous` — the current container may not have logged before dying; the previous instance's logs are the gold.
- `kubectl describe pod` — the exit code tells the story: 137 = SIGKILL (OOM or probe kill), 1 = app error, 127 = command not found (bad entrypoint), 143 = SIGTERM.
- Last State + probe events: distinguish crash-on-start (app error, missing env/secret) from probe-kill (app fine, probe misconfigured).
- `kubectl get events --sort-by=.lastTimestamp` for pulling/config errors around the restarts.
- If silence persists: exec-into-or-debug — `kubectl debug` with a copy of the pod whose command is `sleep`, or reproduce the container locally with `docker run --entrypoint sh -it <image>`.

Strong-answer extras:
- Reference the repo's `crashloop` drill and its muscle: logs --previous before describe is the fix order.
- OOM distinction: `kubectl top pod` + `Last State: OOMKilled` → memory limit; compare against `kubectl describe`'s Limits section.
- Prevention: CI smoke (`docker run --rm incident-api:ci python -c "import app.main"` — literally in this repo's CI) catches import-level death before merge.

## 8. "HPA isn't scaling during a traffic spike."

Says the interviewer: "Load doubled, pods stayed at 2. HPA is configured. Why?"

Speak it like this:
- `kubectl describe hpa -n app` — the three failure classes are all visible here: `targets: <unknown>/60%` means metrics missing; `metrics-server` not installed is the #1 cause (lab has `kubernetes/autoscaling/metrics-server.yaml`).
- Metrics present but no scale: check the utilization math — CPU utilization is against *requests*; if requests are unset, utilization is undefined and HPA is blind.
- Then check bounds: `minReplicas: 2, maxReplicas: 5` — maybe you're already at max; also upscale stabilization window and scale-down behavior.
- Then check the signal: CPU isn't the bottleneck — the API's true limit during the spike is DB or inference latency; CPU stays at 20% while users time out. HPA on the wrong metric is fake autoscaling.

Strong-answer extras:
- Say the dependency implication: scaling the API 2× without postgres headroom just moves the queue.
- KEDA on a custom metric (e.g., in-flight requests or queue depth) as the right tool when CPU is uninformative.
- Thrash prevention: stabilizationWindowSeconds, scaleDown policies; mention that flapping HPA + Argo selfHeal fight if replicas are also pinned in git (`ignoreDifferences`).

## 9. "A secret was committed to git and the repo feeds ArgoCD."

Says the interviewer: "A DATABASE_URL with a real password is in the repo that GitOps mirrors. What happens now?"

Speak it like this:
- Timeline matters: the secret is in git history AND in the cluster AND in Argo CD's cache. State all three.
- Contain (hours): rotate the credential first — rotation is the only real fix; revoke at the DB level; confirm no access-log evidence of misuse.
- Remove: purge from history (git filter-repo / BFG), force-push, invalidate clones; accept that anything leaked to CI logs needs review too.
- GitOps-specific: `selfHeal` will *reapply* the secret from git if removal is botched — break the loop by deleting the Application-managed Secret while fixing the source; then re-sync.
- Prevent: pre-commit + CI secrets scanning, environment-injected secrets (this repo's pattern — DATABASE_URL lives outside the mirrored manifests), External Secrets Operator or SealedSecrets for prod.

Strong-answer extras:
- Point out that deleting the object but syncing again redeploys it — the interviewer is testing whether you know selfHeal is a re-application loop, not a one-shot.
- Mention blast-radius check: which pods consumed the secret env (env-from is visible via `kubectl describe`), and that env-var secrets don't refresh without pod restart — so rotation implies a rollout.

## 10. "Noisy neighbor is starving your service on a shared node."

Says the interviewer: "Intermittent latency spikes correlate with another team's batch job. Prove it, fix it."

Speak it like this:
- Prove it: Prometheus — node-exporter CPU saturation vs pod-level throttling: `rate(container_cpu_cfs_throttled_seconds_total[5m])` per container vs `node_cpu` saturation in the same window; correlate latency (`http_request_duration_seconds`) with throttling spikes.
- Confirm cause: `kubectl top node` + `kubectl describe node` (allocated requests); the batch job probably has no requests/limits — BestEffort QoS, first to be evicted but fat while alive.
- Fix with the platform kit: requests+limits (requests guarantee CFS shares), LimitRange defaults per namespace (the repo's Terraform pattern), ResourceQuota, QoS classes; for hard isolation use taints/tolerations to give the batch job its own node pool.
- Verify: run the batch job, watch `throttled seconds` stay flat on the API pods.

Strong-answer extras:
- Name the thing CPU limits do silently: throttling at 100ms CFS periods — removing CPU limits while keeping requests is a legitimate tuning move; argue it.
- cgroup v2 / static CPU manager policy for true core pinning as the heavyweight answer for the latency-critical service.

## 11. "Argo CD says Synced+Healthy but the change isn't live."

Says the interviewer: "You merged a fix, Argo shows green, production behaves the same. Diagnose."

Speak it like this:
- Check the synced revision, not just the status: `kubectl -n argocd get app incident-platform-dev -o jsonpath='{.status.sync.revision}'` vs the expected commit SHA. In this lab the source is the in-cluster git mirror — if `scripts/gitops-push.sh` didn't run, "Synced" means synced to a stale mirror. Say this; it's the lab-shaped answer and shows you know the repo.
- Verify what Argo actually rendered: `argocd app manifests` (or kubectl get the app + diff live vs desired) — maybe the change is in a file the overlay doesn't include.
- Check the path: the app watches `kustomize/overlays/dev`; a change in `base/` propagates only if the overlay references it.
- Check health-vs-sync: Synced = applied; Healthy = resources report ready; neither means "the change had an effect" — e.g., HPA overwrote `replicas` (controller owns the field) or an admission webhook mutated it.
- Then the escape hatch test: `kubectl diff`/`argocd app diff` — if diff is empty but behavior wrong, the bug is upstream of git.

Strong-answer extras:
- The `ignoreDifferences` lesson: fields owned by controllers (HPA replicas, service ClusterIP) cause OutOfSync flapping — fix by ignoring them, not by reverting the controller.
- State the mental model cleanly: GitOps guarantees *git == cluster config*, not *config == desired user experience*. Validation (smoke tests, `verify.sh` style) is the missing leg.

## 12. "Build me an alert for p95 latency under 500ms."

Says the interviewer: "Write the alert. Whiteboard the PromQL."

Speak it like this:
- Write it: `histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket[5m]))) > 0.5` — exactly the repo's `HighP95Latency` rule; `for: 3m` kills page noise on blips.
- Explain each piece out loud: `rate[5m]` because counters reset; `sum by (le)` before quantile because quantiles don't aggregate; `> 0.5` seconds; `for` for sustained behavior.
- Discuss scope: one global rule vs per-path/per-service labels (`sum by (le, path)`) — bounded cardinality permitting.
- Test it: `promtool test rules` with synthetic series — an alert that's never been fired is a hypothesis.
- Wire it: severity label → Alertmanager route → runbook link in annotation.

Strong-answer extras:
- Volunteer the failure mode: if all traffic sits in one bucket, p95 reports the bucket ceiling — buckets must bracket the SLO.
- Level up: burn-rate/multiwindow version of this alert (SLO-based) as the senior refinement; mention both and say when you page on which.
- Mention the alert exists in this repo at `observability/prometheus/alert-rules.yaml` — naming real artifacts beats generalities.

## 13. "Design multi-region/DR for this platform."

Says the interviewer: "Expand-contract: the platform needs to survive a region loss. Sketch it."

Speak it like this:
- Availability targets first: 99.9% (single region, fast failover) vs 99.99% (active-active multi-region) — say the downtime math (43.8 min/mo vs 4.4 min/mo) and tie scope to target.
- Stateless layer: same manifests/ArgoCD Applications per region (GitOps makes two regions a copy-paste of clusters + ApplicationSets), global traffic manager (DNS/geo-LB/Cloudflare) health-checking each region's ingress.
- Data is the hard part: postgres is the only stateful piece here — async streaming replica + promoted on failure (RPO seconds-to-minutes), or managed HA PostgreSQL per region with cross-region replica. Say the CAP sentence: you accept some data loss (RPO) in failover or you pay for synchronous replication and its latency.
- State the cold reality: inference/model artifacts must be region-local (download at deploy, not at failover), and DNS failover TTLs decide your lower bound on RTO.

Strong-answer extras:
- Game-day answer: rehearsed failover runbook measured quarterly beats an unrehearsed perfect architecture. Mention that this repo's `failures/` drills are exactly that muscle.
- Split-brain: how you prevent dual-writers during partition (single writer via DNS/traffic cutover, fencing on the DB).
- Cost framing: active-passive for 3×9s is ~2× compute; say it.

## 14. "HPA keeps oscillating: scale up, scale down, thrash."

Says the interviewer: "Replicas flap between 2 and 5 every few minutes. Users see latency spikes. Fix the loop."

Speak it like this:
- Name the mechanism first: the autoscaler is a control loop; oscillation = loop dynamics problem (gain too high, no damping) or a feedback signal that changes with replica count.
- Read the loop: `kubectl describe hpa` events history; metric behavior — CPU utilization changes *because* replicas changed (average dilution across pods), classic self-exciting signal.
- Tune: `behavior.scaleDown.stabilizationWindowSeconds` (default 300s; scale-up default is 0), scale-down policies (`percent: 10, periodSeconds: 60`), and check the metric window (a [5m] rate on a spiky workload is exactly the noise-to-signal ratio you don't want).
- Check floor/ceiling interaction: minReplicas 2 / maxReplicas 5 on a small kind cluster means one threshold crossing = 150% capacity delta — step size matters.
- Alternative signal: custom metric tied to work queue (in-flight requests) rather than CPU — CPU on an I/O-bound API is a lagging proxy.

Strong-answer extras:
- Watch for "CPU-limit throttling makes utilization look low while the app is slow" — the trap where limit-induced throttling prevents the metric that would scale you up.
- ArgoCD angle: don't put `replicas` in git when HPA owns it — flapping sync + flapping scale is two loops fighting; `ignoreDifferences` is the peace treaty.

## 15. "The postgres PVC is full."

Says the interviewer: "Primary keeps crash-looping: disk full. Recover, then make it impossible."

Speak it like this:
- Confirm: `kubectl logs <postgres-pod> --previous` and `describe pod` — `No space left on device` in logs; `df` inside the pod or node-exporter `node_filesystem_avail_bytes`.
- Stop the bleeding: scale app writes down or delete/purge old data (archival DELETE + VACUUM), or WAL management if it's WAL bloat (`pg_wal` — archive/WAL retention misconfiguration is the classic full-disk cause; say it).
- Grow the PVC: with `allowVolumeExpansion: true` on the StorageClass, `kubectl edit pvc` to a bigger size — resize without pod rebuild on most provisioners (kind's local-path includes this in modern versions; verify). StatefulSets need per-PVC edits; the STS template change doesn't resize existing claims — mention this gotcha explicitly.
- Prevention: alert at 70% on PVC usage (`kubelet_volume_stats_used_bytes / capacity_bytes`), retention/archival policy, regular `pg_dump` backups tested by restore; size from data-growth telemetry, not from hope.

Strong-answer extras:
- The trap: PVC expansion is one-way (can't shrink), so grow deliberately.
- The deeper trap: edits to `volumeClaimTemplates` of a StatefulSet are immutable — for existing claims you edit each PVC; new claims get the new size. This is a favorite gotcha question.
- Say "backups are validated only by restores" — one line, every senior interviewer nods.
