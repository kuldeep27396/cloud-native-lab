# 03 — Networking & storage: practical lab

[Course](../README.md) / [03 · Networking and storage](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereqs: module 02 complete — `make deploy` succeeded, `svc/api` works on
`localhost:8080` via the port-forward `deploy-core.sh` left running.

## 1. Resolution from inside the cluster

**Predict:** will `http://api:5432` resolve from an api pod? What does the api
pod's `resolv.conf` look like?

```bash
kubectl -n app exec deploy/api -- cat /etc/resolv.conf
kubectl -n app exec deploy/api -- python -c \
  "import socket; print(socket.gethostbyname('postgres'))"
```

```text
~nameserver 10.96.0.10
~search app.svc.cluster.local svc.cluster.local cluster.local
~10.244.x.x
```

Then try the full DNS name from a disposable client pod:

```bash
kubectl -n app run netcheck --rm -i --image=curlimages/curl --restart=Never -- \
  curl -sf http://api.app.svc.cluster.local/readyz && echo " dns ok"
```

```text
~ dns ok
```

## 2. Service types, concretely

```bash
kubectl -n app get svc
kubectl -n app get svc/api -o jsonpath='{.spec.type}{"\t"}{.spec.clusterIP}{"\n"}'
kubectl -n app get svc/postgres -o jsonpath='{.spec.type}{"\t"}{.spec.clusterIP}{"\n"}'
```

```text
~ClusterIP    10.96.x.x
~ClusterIP    None
```

**Predict:** why is postgres headless (`clusterIP: None`)? Because its clients
need the pod's DNS name, not load balancing — a StatefulSet's stable identity.

## 3. EndpointSlice lifecycle

```bash
kubectl -n app get endpointslice
kubectl -n app get endpointslice -l kubernetes.io/service-name=api -o yaml | \
  grep -E 'name:|ready:|address:' | head -10
kubectl -n app delete pod -l app=api --force >/dev/null 2>&1 || true
kubectl -n app rollout status deploy/api
kubectl -n app get endpoints api
```

Watch the addresses change while `svc/api` and its ClusterIP do not.

## 4. StatefulSet + PVC: data must survive

```bash
kubectl -n app get pods -l app=postgres
kubectl -n app get pvc
```

```text
~NAME              STATUS   VOLUME     CAPACITY   STORAGECLASS
~data-postgres-0   Bound    pvc-…    1Gi        standard
```

**Predict:** you killed `postgres-0` in module 02 — where does the PVC point
now? Look at:

```bash
kubectl -n app describe pvc data-postgres-0 | grep -E 'Mounted By|Bound'
```

Originally: `Mounted By: postgres-0` — same PVC, same claim for the same pod
identity, *regardless of which node the pod lands on*.

## 5. The persistence test

```bash
# create data through the API (deploy-core.sh already port-forwards svc/api on :8080)
curl -sf -X POST http://localhost:8080/incidents \
  -H 'content-type: application/json' \
  -d '{"title":"pvc survival test"}' | head -3

kubectl -n app delete pod postgres-0
kubectl -n app rollout status statefulset/postgres
kubectl -n app get pods -l app=postgres
```

**Predict:** after `postgres-0` restarts on its PVC, will `/incidents` return
the row you just posted, or start empty?

```bash
curl -s http://localhost:8080/incidents | grep -o "pvc survival test"
```

```text
~pvc survival test
```

The PVC outlived the pod. That's the StatefulSet + PVC contract.

## 6. NetworkPolicy: block the database from strangers

`kubernetes/security/network-policy.yaml` says: only pods labeled `app=api` may
reach postgres on 5432.

```bash
kubectl apply -f kubernetes/security/network-policy.yaml
kubectl -n app run netprobe --rm -i --image=busybox --restart=Never -- \
  sh -c 'nc -z -w 3 postgres 5432; echo "exit=$?"'
```

```text
~exit=1
```

**Predict:** will this fail before or after you add the NetworkPolicy? (The
file says: kind's kindnet enforces NetworkPolicy since kind v0.24.) Now run the
same probe from an api-labeled pod — it should succeed.

## Done when

- [ ] `postgres` resolves from a pod to a pod IP, `api` to a ClusterIP, and the
      `search` domain makes short names work.
- [ ] You deleted postgres-0 and the data persisted.
- [ ] `nc -z postgres 5432` fails from a non-api pod, succeeds from an api pod.
- [ ] `kubectl -n app get pvc` shows `data-postgres-0` Bound both before and after pod deletion.

## At work this week

Take any stateful workload your team runs untemplated (hand-deployed StatefulSet,
hand-managed PVs). Add one `volumeClaimTemplates` + headless Service in the
pattern of `kubernetes/workloads/postgres-statefulset.yaml`. It's usually 30
lines and removes a whole class of "where did my data go" incidents.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 04 · Security and scheduling →](../04-security-scheduling/README.md)**
