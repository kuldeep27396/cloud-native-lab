# 02 — Kubernetes core: practical lab

[Course](../README.md) / [02 · Kubernetes core](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Prereqs: `make doctor` passes, no cluster yet or a cluster you're OK replacing.

## 1. Create a real 3-node cluster

```bash
make cluster-multi
```

```text
~Deleting cluster "lab" ... (if present)
~Creating cluster "lab" ...
~Set kubectl context to "kind-lab"
```

Verify nodes and zones (the `Makefile`'s kind config puts workers in `z1`/`z2`):

```bash
kubectl get nodes -L zone
```

```text
~NAME                 STATUS   ROLES           AGE   ZONE
~lab-control-plane    Ready    control-plane   1m
~lab-worker           Ready    <none>          1m     z1
~lab-worker2          Ready    <none>          1m     z2
```

**Predict:** with `replicas: 2` in the api Deployment and both workers eligible,
will both replicas land on `lab-worker` (one node) by default? What would make
them split?

## 2. Build and deploy the core stack

**Predict:** `deploy-core.sh` ends by waiting for three rollouts (api
Deployment, postgres StatefulSet, db-init Job) then curl'ing `/readyz`. Which
of the three can succeed while the stack is still broken end-to-end? (db-init —
it's done once; readiness of the others is what matters.)

```bash
make deploy
```

```text
~deployment.apps/api created
~statefulset.apps/postgres created
~job.batch/db-init created
~deployment "api" successfully rolled out
~statefulset "postgres" successfully rolled out
~http://localhost:8080/readyz <- api readyz
```

`deploy-core.sh` waits for rollouts and then port-forwards `svc/api` for you.

## 3. Inspect the actual objects

```bash
kubectl -n app get pods -l app=api -o wide
kubectl -n app get deploy/api svc/api
kubectl -n app get endpoints api
kubectl -n app describe pod -l app=api | grep -E 'Node:|IP:|Ready:|Started:'
```

**Predict:** how many IPs should the `endpoints` list show? (The Deployment says
2, but what else could add one? None — it's exactly the ready pods.)

Confirm the spread you predicted in step 1 exists because of the manifest's
`topologySpreadConstraints`. Without it, the scheduler is free to pack both
pods on one worker.

## 4. Service stability while pods churn

Also grab the Service's IP before and after:

```bash
kubectl -n app get svc/api -o jsonpath='{.spec.clusterIP}{"\n"}'
kubectl -n app delete pod -l app=api
kubectl -n app rollout status deploy/api
kubectl -n app get svc/api -o jsonpath='{.spec.clusterIP}{"\n"}'
kubectl -n app get endpoints api
kubectl -n app port-forward svc/api 8080:80 &
curl -sf http://localhost:8080/readyz && echo " ready"
```

The Service stayed `10.96.x.x`; the EndpointSlice rewrote itself after the
pods were replaced.

## 5. Break it on purpose

```bash
make break SCN=wrong-image
```

```text
~broke: wrong-image — investigate, then: scripts/recover.sh wrong-image
```

```bash
kubectl -n app get pods -l app=broken-image
kubectl -n app describe pod -l app=broken-image | tail -12
```

```text
~Failed to pull image "incident-api:does-not-exist": not found
~Back-off pulling image ...
```

Then:

```bash
make break SCN=crashloop
kubectl -n app get pod crashy
kubectl -n app logs crashy --previous
```

**Root cause before you read the YAML:** `wrong-image` pulls a tag that doesn't
exist; `crashloop` exits 1 immediately ("db config missing"). Recover:

```bash
make recover SCN=wrong-image
make recover SCN=crashloop
```

## 6. k9s

```bash
k9s -n app
```

Space to pause, arrows to move, `:pods` to jump, `l` logs, `d` describe, `s`
shell. Leave it running while you re-run the break drills above — the view is a
live window into the same API calls you just made.

## Done when

- [ ] `kubectl get nodes -L zone` shows 3 nodes and both workers have zones.
- [ ] Both `api` pods are Ready and land on different workers.
- [ ] Deleting a pod changed the EndpointSlice but not the Service IP.
- [ ] You found `wrong-image`'s error with `describe` before reading the YAML.
- [ ] `scripts/recover.sh` cleaned both broken workloads.

## At work this week

Find a service deployed by hand or by a bespoke script. Write its Deployment +
Service + one probe in a PR, exactly in the style of
`kubernetes/fundamentals/`, even if you don't merge it. You'll learn more in
that diff than in a week of reading.

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 03 · Networking and storage →](../03-networking-storage/README.md)**
