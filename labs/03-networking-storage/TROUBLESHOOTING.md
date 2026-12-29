# 03 — Networking & storage: troubleshooting

## Case 1 — `curl http://api:5432` from an api pod hangs or returns "connection refused"

**Diagnostic path**

```bash
kubectl -n app exec deploy/api -- python -c \
  "import socket; print(socket.gethostbyname('postgres'))"
kubectl -n app get svc/postgres
kubectl -n app get endpoints postgres
```

**Root cause.** DNS succeeded (you got an IP), but no endpoint is listening.
Check `kubectl -n app get pod postgres-0` — the pod must be Running and Ready.
Also: are you hitting the Service port that maps to the container port 5432?
The Service maps `port: 5432 → targetPort: 5432`; the api pod's `DATABASE_URL`
points at that.

## Case 2 — Data is gone after deleting postgres-0

**Diagnostic path**

```bash
kubectl -n app get pvc
kubectl -n app get pv
kubectl -n app describe pvc data-postgres-0
curl -s http://localhost:8080/incidents
```

**Root cause.** The PVC `data-postgres-0` should still be Bound — the data
survived only if it was actually written there. Check that the API request you
meant to preserve returned 201 beforehand; otherwise the row never reached the
volume in the first place. Also confirm postgres is using `/var/lib/postgresql/data`
(the volumeMount in the template).

## Case 3 — `kubectl -n app get endpoints api` shows `<none>` right after deploy

**Diagnostic path**

```bash
kubectl -n app get pods -l app=api --show-labels
kubectl -n app get svc/api -o jsonpath='{.spec.selector}{"\n"}'
kubectl -n app describe pod -l app=api | grep -E 'Ready|Conditions|Events'
```

**Root cause.** A mismatch between the Service's `selector` and the pods'
labels, or the pods aren't Ready (probes failing) so they're excluded. This is
the exact bug `failures/wrong-selector.yaml` simulates. Check labels before
anything else; a missing endpoint is rarely a network problem.

## Case 4 — NetworkPolicy applied but traffic isn't blocked (or everything stops)

**Diagnostic path**

```bash
kubectl -n app get networkpolicy
kubectl -n app get pods -l app=api -o yaml | grep -E 'cni|network' 2>/dev/null
kubectl -n app exec deploy/api -c api -- nc -z postgres 5432 -w 3
kubectl version --short
```

**Root cause.** NetworkPolicy is only enforced by a CNI that implements it.
kind's kindnet does zero-configuration since kind v0.24; on clusters with a
different CNI it's silently inactive. If everything stopped working instead,
you set the `podSelector` to `{}` and blocked the entire namespace.

## Case 5 — PVC is Pending and postgres-0 never starts

**Diagnostic path**

```bash
kubectl -n app describe pvc data-postgres-0 | grep -A10 Events
kubectl get storageclass
kubectl -n app describe pod postgres-0 | grep -A15 Events
```

**Root cause.** StorageClass not found (deleted or typo), the provisioner
can't satisfy node constraints your pod placement demands, or you ask for more
storage than the backend can give. On kind this almost always means the
`standard` storage class was deleted or renamed.

## Case 6 — Ingress works in the cluster but browser gets a blank page on :8081

**Diagnostic path**

```bash
docker ps | grep lab-frontend
kubectl -n app get pods -l app=frontend   # if it's on compose, not k8s
curl -s http://localhost:8081/ | head -5
```

**Root cause.** The frontend is a **compose** container, not a Kubernetes pod —
look at `docker/compose.yaml`. It's the last thing left on Docker in this course
and exists exactly to show what "before Kubernetes" looks like. Restart it with
`make docker-up`; it's not part of any `kubernetes/` manifest.

## Case 7 — NodePort on kind: `curl http://localhost:30080` refused after cluster create

**Diagnostic path**

```bash
kubectl -n istio-system get svc istio-ingressgateway 2>/dev/null || echo "istio not installed yet"
kubectl describe node lab-control-plane | grep -A3 Addresses
docker port lab-control-plane
```

**Root cause.** The NodePort `30080` is a *container port* only reachable
because the kind config's `extraPortMappings` forwards host `:80` → container
`:30080`. If something else is on 80 or the mapping didn't apply, the flow breaks.
Also confirm the gateway Service's NodePort is actually 30080 (module 08's
`istio-setup.sh` patches it).
