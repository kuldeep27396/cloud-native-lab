# 04 — Security & scheduling: practical lab

[Course](../README.md) / [04 · Security and scheduling](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereq: `make deploy` is up from module 02/03.

## 1. Probes: watch readiness flip

```bash
kubectl -n app get pods -l app=api
kubectl -n app exec deploy/api -- python -c \
  "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/readyz')"
kubectl -n app describe pod -l app=api | grep -A18 Probes
```

**Predict:** changing `readinessProbe` to hit port 9090 (app is on 8080) — what
shows in `kubectl -n app get endpoints api`? Then try the failure scenario:

```bash
make break SCN=bad-probe
kubectl -n app get endpoints api-broken
kubectl -n app describe deploy/broken-probe | grep -A6 Readiness
```

```text
~api-broken   ...   <none>
```

**Root cause before you open the YAML:** the probe hits 9090; the app listens
on 8080. Recover with `make recover SCN=bad-probe`.

## 2. Requests and OOMKilled

```bash
make break SCN=oom
kubectl -n app get pods -l app=oom-victim -w
kubectl -n app describe pod -l app=oom-victim | grep -E 'Last State|Reason|Exit Code'
kubectl -n app top pod -l app=oom-victim
```

```text
~Last State: Terminated    Reason: OOMKilled    Exit Code: 137
```

**Predict:** the container tries to allocate ~10 GB with a `64Mi` limit. Which
one wins — the allocation or the cgroup? The cgroup: the kernel SIGKILLs it.

Recover:

```bash
make recover SCN=oom
```

## 3. metrics-server + HPA

```bash
./scripts/setup-metrics-server.sh
kubectl apply -f kubernetes/scheduling/hpa.yaml
kubectl -n app get hpa
```

```text
~NAME   REFERENCE       TARGETS   MINPODS   MAXPODS   REPLICAS
~api    Deployment/api  8%/60%    2         5         2
```

**Predict:** generate load — what CPU% does utilization need to cross for the
HPA to scale above 2?

```bash
kubectl -n app run loadgen --rm -i --image=busybox --restart=Never -- \
  sh -c 'while true; do wget -q -O- http://api/healthz > /dev/null; done' &
LOADPID=$!
watch -n2 kubectl -n app get hpa api
kill $LOADPID
```

Watch replicas rise (up to 5), then fall after the loop stops. This is the HPA's
whole job — nothing fancier.

## 4. PDB + drain on the multi-worker cluster

```bash
kubectl -n app get pods -l app=api -o wide
kubectl cordon lab-worker2
kubectl drain lab-worker2 --ignore-daemonsets
kubectl -n app get pdb api
kubectl -n app get pods -l app=api -o wide
kubectl uncordon lab-worker2
```

```text
~evicting pod app/api-xxxx
~data/postgres-0 skipped
~pdb/api   min-available: 1   current healthy: 1   desired healthy: 1
```

**Predict:** why does `drain` succeed one pod at a time and not take both
replicas at once? Because the PDB (`minAvailable: 1`) allows exactly one
disruption while two are required-to-exist. The eviction API enforced it.

## 5. RBAC: prove the api can do *only* what it needs

```bash
kubectl -n app auth can-i get configmap/api-config --as=system:serviceaccount:app:api
kubectl -n app auth can-i list pods --as=system:serviceaccount:app:api
kubectl -n app auth can-i delete secrets --as=system:serviceaccount:app:api
```

```text
~yes
~no
~no
```

**Predict:** which verb is granted here? Only `get` on one ConfigMap
(`kubernetes/security/rbac.yaml`).

## 6. securityContext in practice

```bash
kubectl -n app exec deploy/api -c api -- id
kubectl -n app exec deploy/api -c api -- touch /tmp/x; echo "tmp write: $?"
kubectl -n app exec deploy/api -c api -- touch /x; echo "rootfs write: $?"
```

```text
~uid=10001(app) gid=10001
~tmp write: 0
~rootfs write: 1
```

`runAsNonRoot` + `capabilities.drop: [ALL]` + `readOnlyRootFilesystem: false`
means: writable tmp, unwritable system dirs, no escalations, no capabilities.

## Done when

- [ ] You caused and fixed a readiness-broken pod and an OOMKilled pod.
- [ ] `get hpa api` showed replicas growing under load and shrinking after.
- [ ] `drain` printed a PDB notice for the pod it refused to evict at once.
- [ ] `auth can-i list pods` as the api SA returned `no`.

## At work this week

Pick one service with no probes. Add a `readinessProbe` that fails when its
dependencies are down (not just "process up") and set a memory limit. Run
`kubectl top pod` on your staging namespace for a week before touching either.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 05 · Helm and Kustomize →](../05-helm-kustomize/README.md)**
