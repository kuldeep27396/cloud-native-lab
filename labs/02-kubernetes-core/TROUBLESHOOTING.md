# 02 — Kubernetes core: troubleshooting

## Case 1 — `make cluster-multi` never finishes creating the cluster

**Diagnostic path**

```bash
colima status
docker ps | grep kind-control-plane
docker logs $(docker ps -qf name=lab-control-plane) 2>&1 | tail -30
kubectl cluster-info
```

**Root cause.** Colima is down (start it), a stale cluster definition from a
previous run is half-deleted (`make cluster-multi` deletes first, but check
`kind get clusters`), or the VM doesn't have the 6GB the lab config demands and
the API server is OOMing inside the kind node. Check colima's VM size first.

## Case 2 — `make deploy` finishes but `kubectl -n app get pods` shows nothing

**Diagnostic path**

```bash
kubectl get namespaces app
kubectl -n app get deploy,statefulset,job
kubectl -n app get events --sort-by=.lastTimestamp | tail -15
```

**Root cause.** The namespace exists but the Deployment's objects were created
in a different context (kubectl pointed at a different cluster — check
`kubectl config current-context` is `kind-lab`) or the apply step silently
failed and only `rollout status` errored. Events tell you which.

## Case 3 — Pods are Pending forever, no error text

**Diagnostic path**

```bash
kubectl -n app describe pod <pod> | grep -A20 Events
kubectl get nodes -o wide
kubectl -n app get resourcequota,limitrange
```

**Root cause.** `Unschedulable` usually means spare capacity or constraints:
requests too big for the 4 CPU/6GB colima VM, a node you're trying to avoid,
or — in this lab's topology-spread setup — a mismatch between what the
Deployment wants and what the cluster's labels offer. `describe` prints the
exact unmet predicate.

## Case 4 — Pod Running but Service curl returns connection refused

**Diagnostic path**

```bash
kubectl -n app get endpoints api
kubectl -n app get pod -l app=api --show-labels
kubectl -n app get svc/api -o jsonpath='{.spec.selector}'
kubectl -n app logs deploy/api --tail=5
```

**Root cause.** The Service has no endpoints: the selector doesn't match the
pods' labels, the pods aren't Ready (probe failing), or the pod's containerPort
doesn't match the Service's targetPort. Check selector-vs-labels before anything
else.

## Case 5 — Rollout stuck at "Updating" for minutes

**Diagnostic path**

```bash
kubectl -n app rollout status deploy/api --timeout=10s
kubectl -n app get replicaset -l app=api
kubectl -n app describe pod -l app=api --sort-by=.metadata.name | grep -E 'Status|State|Reason'
```

**Root cause.** The new ReplicaSet has 0 ready: new pods are unschedulable,
ImagePullBackOff, or failing readiness and never promoted to endpoints.
`rollout status` is cheap; the interesting clue is whether the *new* ReplicaSet
has any Ready pods at all.

## Case 6 — `make break SCN=crashloop` then recovering doesn't clear it

**Diagnostic path**

```bash
kubectl -n app get pod crashy
kubectl -n app logs crashy
kubectl -n app logs crashy --previous
scripts/recover.sh crashloop
kubectl -n app get pod crashy
```

**Root cause.** `recover.sh` deletes by the manifest file, which removes what
was applied. If it still exists, you either applied it twice (apply the same
file twice — second is a no-op) or something else recreated it (a different
manifest with the same pod name). Check `kubectl get pod crashy -o
jsonpath='{.metadata.ownerReferences}'` — a stray owner means an unrelated
controller is resurrecting it.

## Case 7 — k9s connects but shows no pods under `:pods`

**Diagnostic path**

```bash
kubectl config current-context
kubectl -n app get pods --all-namespaces=false
k9s --log-level debug
```

**Root cause.** k9s is pointing at a different context than `kind-lab` (k9s
uses your current context by default). Switch with `kubectl config use-context
kind-lab`, restart k9s, and check the namespace filter line (`/all` or `/app`).
Also: k9s crashed without a TTY if you ran it from a script — it needs an
interactive terminal.

## Case 8 — Delete a worker node while pods are running

**Diagnostic path**

Simulate a node disappearing from the control plane's point of view:

```bash
kubectl delete node lab-worker2   # node object gone; pods on it go NotReady
kubectl get nodes
kubectl -n app get pods -l app=api -o wide
kubectl -n app describe pod -l app=api | grep -A5 Events
```

**Root cause.** This simulates node loss. The Deployment controller sees one
pod gone and recreates it on the surviving worker; `topologySpreadConstraints`
with `ScheduleAnyway` allows the skew during replacement. If you used
`DoNotSchedule` you'd have an unschedulable pod until you restore the node.
