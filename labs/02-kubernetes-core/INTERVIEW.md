# 02 — Kubernetes core: interview questions

**Q: What are the four control-plane components and what does each do?**
API server (the only front door for all reads/writes), etcd (the compliant,
consistent store of all state), scheduler (binds pending pods to nodes), and
controller-manager (reconciles desired vs observed state for every built-in
type). Nothing else can change cluster state without going through the API
server.

Follow-ups: which one is not a control loop? Which one would you snapshot
for disaster recovery?

**Q: What's the difference between a Deployment and a ReplicaSet?**
A ReplicaSet only guarantees N pods matching some selector exist; a Deployment
owns ReplicaSets and adds rollout history, surge/unavailable strategy, and
rollback. You manage the Deployment; the ReplicaSet is an implementation detail
you only touch for debugging.

Follow-ups: why does rolling back a Deployment create a *new* ReplicaSet name?

**Q: Pods come and go. What gives you a stable endpoint?**
A Service selects pods by label and gets a stable ClusterIP and DNS name; the
kube-proxy / CNI dataplane rewrites traffic to whichever pods are currently
Ready. Deployments replace pods, Services don't care. EndpointSlices (not a
static list) track the live memberships.

Follow-ups: where would you look to see which pod IP got traffic?

**Q: What happens during a rolling update at the object level?**
The Deployment scales up a *new* ReplicaSet while scaling down the old one,
bounded by `maxSurge`/`maxUnavailable`. Old pods get a SIGTERM and termination
grace; new pods only get traffic once their readiness probe passes. `revisionHistoryLimit`
caps the retained old ReplicaSets (2 here).

Follow-ups: what makes a rollout "stuck", and which command confirms it?

**Q: Why does `kubernetes/fundamentals/deployment.yaml` spread pods?**
`topologySpreadConstraints` with `maxSkew: 1` and `topologyKey: kubernetes.io/hostname`
means the two replicas can differ by at most one pod per node — so one worker
can die and the Service still has a live backend. Without it, the scheduler
may colocate them for packing efficiency.

Follow-ups: when would you use `DoNotSchedule` instead of
`ScheduleAnyway`?

**Q: What's the difference between a Pod's `IP` and a Service's `IP`?**
The Pod IP is ephemeral and dies with the pod; the Service IP (ClusterIP) is a
virtual VIP that persists for the Service's lifetime and is load-balanced across
ready pods. Most in-cluster traffic should hit the Service.

Follow-ups: what breaks when the Service selector typo'd?

**Q: What does `kubectl rollout status` actually wait for?**
For the Deployment controller to report the rollout complete — which means the
current ReplicaSet reached full availability and the old one drained. It watches
the Deployment's `status.conditions`, not just "pods exist."

Follow-ups: what's the difference between `rollout status` and
`kubectl wait --for=condition=ready pod`?

**Q: CrashLoopBackOff — what's the one command that explains it fastest?**
`kubectl logs <pod> --previous`, because the current container start hasn't
produced its own logs yet; the *previous* terminated container carries the
stack trace. `kubectl describe pod` then shows `Last State: Terminated` with
the exit code.

Follow-ups: which three causes cover 90% of CrashLoopBackOffs?

**Q: ImagePullBackOff — common causes in a kind/laptop cluster?**
The tag doesn't exist (`incident-api:does-not-exist` in the lab), the image was
never loaded into the cluster (`kind load` forgotten), or `imagePullPolicy:
Always` tries to pull from a registry that doesn't have it. `kubectl describe`
names the exact error.

Follow-ups: why does this rarely happen with a private registry but often on
kind?

**Q: What are namespaces for, and what are they NOT for?**
They're a scoping and RBAC boundary — quotas, policies, and names all live
there. They are *not* an isolation boundary by themselves: pods in two
namespaces share the node's kernel and can talk unless a NetworkPolicy says
otherwise.

Follow-ups: what cluster-scoped resources ignore namespaces entirely?

**Q: What's in a "healthy" Deployment manifest?**
A label selector matching the pod template, a sensible replica count, a
ServiceAccount, readiness/liveness/startup probes, resource requests/limits,
and a securityContext. `kubernetes/fundamentals/deployment.yaml` is the
reference. Missing probes is the most common real-world bug.

Follow-ups: which field specifically protects against one bad version killing
traffic?

**Q: What's the scheduler's job, and what can't it do?**
It picks which node each unscheduled pod runs on, based on requests,
taints/tolerations, affinity, and topology spread. It cannot reschedule a
running pod (a controller does that after a failure or eviction), and it
cannot know about memory pressure the pod itself causes after it's running.

Follow-ups: what subsystem removes a pod that's been evicted by the kubelet?
