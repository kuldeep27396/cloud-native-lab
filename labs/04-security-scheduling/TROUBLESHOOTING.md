# 04 — Security & scheduling: troubleshooting

## Case 1 — Pod stays `Running` but has zero endpoints; `curl` returns nothing

**Diagnostic path**

```bash
kubectl -n app get pods -l app=broken-probe --show-labels
kubectl -n app get endpoints api-broken
kubectl -n app describe pod -l app=broken-probe | grep -A15 'Readiness'
kubectl -n app exec deploy/broken-probe -- curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/readyz
```

**Root cause.** Readiness probe hits 9090, app listens on 8080 — probe fails,
pod stays unready, Service drops it from EndpointSlice. This is `failures/bad-probe.yaml` —
diagnose before opening the file.

## Case 2 — HPA shows `0%/60%` and never scales even under load

**Diagnostic path**

```bash
kubectl -n app get hpa api
kubectl -n app get apiservice v1beta1.metrics.k8s.io
kubectl top nodes
kubectl -n kube-system logs deploy/metrics-server --tail=10
```

**Root cause.** metrics-server is missing, unhealthy, or the HPA has no
`requests` to compute utilization against. `kubernetes/scheduling/hpa.yaml`
targets CPU — utilization is `cpu-used ÷ cpu-request`, so forget the request
and HPA reports `unknown`. Run `scripts/setup-metrics-server.sh` if not yet.

## Case 3 — `kubectl drain lab-worker2` hangs at "evicting pod…"

**Diagnostic path**

```bash
kubectl -n app get pdb api
kubectl -n app get pods -l app=api -o wide
kubectl get nodes
kubectl -n api describe pdb api | grep -E 'Allowed|Disruptions'
```

**Root cause.** The PDB won't allow the eviction because there would be zero
healthy pods left (`minAvailable: 1`). This is working as designed. Options:
add another replica first, or fix the reason the replacement can't schedule
(Pending → unschedulable events). Do not `--force` your way past a PDB in
prod — that's deliberately why PDBs exist.

## Case 4 — Pods get OOMKilled immediately even though `requests.memory` is set

**Diagnostic path**

```bash
kubectl -n app describe pod -l app=oom-victim | grep -E 'Limits|Requests|Last State|Reason'
kubectl -n app logs deploy/oom-victim --tail=10
kubectl -n app top pod -l app=oom-victim
```

**Root cause.** The limit (64Mi) is the hard ceiling — requests don't change
it. If the process legitimately needs more than the limit, raise the limit.
Also: limits exceed node allocatable on a 4 CPU/6GB colima VM, and the pod's
request can make it unschedulable entirely.

## Case 5 — `kubectl auth can-i` says `no` for something you expect to work

**Diagnostic path**

```bash
kubectl -n app auth can-i --list --as=system:serviceaccount:app:api
kubectl -n app get role,rolebinding
kubectl -n app describe role api
kubectl -n app describe rolebinding api
```

**Root cause.** Either the Role's `resourceNames` whitelist doesn't include the
specific ConfigMap key the code asks for, the RoleBinding points to the wrong
namespace or ServiceAccount name, or the `can-i` you're testing isn't the
verb/resource pair granted. `can-i --list` shows the complete capability.

## Case 6 — `seccomp` or `capabilities.drop` broke the app at startup

**Diagnostic path**

```bash
kubectl -n app describe pod -l app=api | grep -E 'securityContext|seccomp|Capabilities'
kubectl -n app logs deploy/api --tail=15
kubectl -n app exec deploy/api -c api -- python -c \
  "import socket; s=socket.socket(); s.bind(('0.0.0.0', 8080))"
```

**Root cause.** `RuntimeDefault` seccomp allows normal syscalls, but the app
tried `execve`, `mount`, or raw-socket operations the default filter blocks,
or the port binding needed root (it doesn't here — uvicorn binds 8080 fine).
Temporarily remove one restriction to confirm, then add the specific
capability (like `NET_BIND_SERVICE`) instead of undoing everything.

## Case 7 — Topology spread has one pod on every node but the Service still routes mostly to one

**Diagnostic path**

```bash
kubectl -n app get pods -l app=api -o wide
kubectl -n app get endpoints api
kubectl -n app get svc/api -o yaml | grep -E 'sessionAffinity|externalTrafficPolicy|internalTrafficPolicy'
```

**Root cause.** Distribution across nodes and traffic distribution are separate
problems: kube-proxy picks endpoints pseudo-randomly, so 2 replicas can never
be perfectly even. Also: sticky sessions are not on; decide if you need
`sessionAffinity`. Check actual hit distribution under load with the HPA on.
