# 04 — Security & scheduling: interview questions

**Q: Difference between readiness and liveness?**
Readiness controls whether a pod receives Service traffic; liveness controls
whether the kubelet should restart the container. Liveness answers "is this
process deadlocked?", readiness answers "should this pod take requests right
now." Never put the same check in both — that's when a restart loop replaces
a temporary traffic pause.

Follow-ups: which one applies to a startup-slow app before the others?

**Q: What's OOMKilled and what does exit code 137 actually mean?**
The container exceeded the cgroup memory limit; the kernel fired SIGKILL.
137 = 128 + 9 (SIGKILL). Find it in `kubectl describe pod` under `Last State:
Terminated` and confirm with `kubectl top pod`.

Follow-ups: what does a memory *request* change about scheduling but not
about OOM?

**Q: How does the HPA decide to scale?**
It reads the current CPU/memory utilization relative to requests (or a custom
metric) from the Metrics API, computes desired replicas as
`ceil(current × current-utilization ÷ target)`, and applies it within
minReplicas/maxReplicas. Without metrics-server, nothing to read — no scaling.

Follow-ups: what target does `averageUtilization: 60` mean?

**Q: Why is the api Deployment's topologySpreadConstraints set the way it is?**
`maxSkew: 1` + `topologyKey: kubernetes.io/hostname` forces the two replicas
within one pod per node, but `ScheduleAnyway` still lets them colocate if
placement becomes truly impossible. On the two-worker cluster you designed in
module 02 this means one worker can die and traffic keeps routing.

Follow-ups: what change when there are 3 workers and only 2 replicas?

**Q: PodDisruptionBudget protects against what — node failures?**
No: PDBs only govern *voluntary* disruptions (drain, upgrade, scale-down of the
placement path). A node crash is involuntary and ignores them. With
`minAvailable: 1` on a 2-replica Deployment the eviction API refuses to
simultaneously remove both pods.

Follow-ups: during a rolling upgrade, which object is the one that *ephemerally*
lets you go below `minAvailable`?

**Q: What does `kubectl top` need that a bare kind cluster doesn't have?**
The Metrics API. On kind the kubelet serves self-signed certs, so
`scripts/setup-metrics-server.sh` explicitly installs metrics-server with
`--kubelet-insecure-tls`, and then `kubectl top nodes/pods` and HPA both work.

Follow-ups: which two things in this lab depend on that script?

**Q: Least RBAC for an app that only reads its ConfigMap?**
Create a dedicated ServiceAccount, a Role that allows `get` on that one
ConfigMap by name (`resourceNames`), and a RoleBinding to the ServiceAccount
in the app's namespace. Nothing wider. Test with `kubectl auth can-i`.

Follow-ups: what `can-i` call proves the api can't list pods?

**Q: What does dropping `capabilities: [ALL]` actually remove?**
Every Linux capability: no `CAP_NET_RAW` (so no ping from the container), no
`CAP_SYS_ADMIN` (so no mount, no nsenter tricks), no `CAP_MKNOD`. The
application here doesn't need any of them; if it did, you add back exactly one.

Follow-ups: what does `seccompProfile: RuntimeDefault` add on top?

**Q: `resources.limits` on CPU — what happens when you cross it?**
Throttling: the process is slowed to its CPU quota, not killed. Memory exceeds
the limit → killed. Requests on CPU are a scheduling guarantee; on memory, an
eviction priority hint (BestEffort evicts first).

Follow-ups: what's the QoS class of the api pod as defined in the repo?

**Q: Rolling restart near PDB limits — how do you safely drain a worker?**
Cordon first (no new pods), then drain. The drain controller evicts pods one at
a time and respects the eviction API: with `minAvailable: 1`, it waits for the
replacement to be Ready somewhere else before evicting the next one. Uncordon
once healthy.

Follow-ups: why are DaemonSet pods exempt in the command?

**Q: What should go into production Deployment's securityContext?**
`runAsNonRoot: true`, `allowPrivilegeEscalation: false`, `capabilities:
drop: ["ALL"]`, `seccompProfile: { type: RuntimeDefault }` — exactly the repo's
deployment. Add `readOnlyRootFilesystem: true` if your app doesn't need temp
writes (then mount an `emptyDir`).

Follow-ups: which one can't be set if your binary uses `setuid`?
