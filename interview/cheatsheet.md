# Course cheatsheet — the commands you actually run

Scope: this repo. Context: `kind-lab`. Namespace: `app` unless stated. No decoration, no memorization fluff.

## kubectl — the 30 that matter

```bash
# --- look ---
kubectl config current-context                       # safety: must say kind-lab before anything below
kubectl get pods -n app -o wide                      # who runs where, READY column first
kubectl get all -n app                               # pods+svc+deploy quick board
kubectl get events -n app --sort-by=.lastTimestamp   # what the cluster is complaining about
kubectl describe pod -n app <pod>                    # probes, exit codes, events — triage hub
kubectl logs -n app <pod>                            # current container
kubectl logs -n app <pod> --previous                 # the dead container (CrashLoopBackOff)
kubectl get endpoints,endpointslice -n app           # "Service resolves but nobody answers" starts here
kubectl top pod -n app && kubectl top node           # is OOM/throttle real? (needs metrics-server)
kubectl get deploy,rs,pod -n app                     # walk the controller chain top-down
kubectl rollout status -n app deploy/api             # is the rollout done or stuck
kubectl rollout history -n app deploy/api            # revisions

# --- change ---
kubectl apply -f kubernetes/fundamentals/            # declarative; idempotent
kubectl apply -k kustomize/overlays/dev              # kustomize overlay apply
kubectl kustomize kustomize/overlays/prod            # render only, eyes on YAML
kubectl set image -n app deploy/api api=incident-api:2.0.0   # quick change (not GitOps-safe)
kubectl rollout undo -n app deploy/api               # back one revision
kubectl scale -n app deploy/api --replicas=3         # manual scale (HPA will fight you)
kubectl delete pod -n app <pod>                      # recycle one pod
kubectl delete -n app -f kubernetes/fundamentals/    # tear down

# --- debug ---
kubectl run -n app tmp --rm -it --image=busybox:1.36 -- sh   # in-cluster scratch pod
kubectl exec -n app deploy/api -c api -- env | sort  # what's the container actually seeing
kubectl port-forward -n app svc/api 8080:80 &        # laptop → Service, bypass everything
kubectl debug -n app <pod> -it --image=busybox:1.36 --target=api   # ephemeral debug container
kubectl explain deployment.spec.template.spec.containers.readinessProbe  # schema on demand
kubectl get pod -n app <pod> -o jsonpath='{.spec.containers[0].resources}'   # one field, no noise
kubectl wait -n app --for=condition=ready pod -l app=api --timeout=60s       # scripts use this
kubectl auth can-i get configmaps --as=system:serviceaccount:app:api -n app  # RBAC question, answered
kubectl drain <node> --ignore-daemonsets --delete-emptydir-data              # node maintenance
kubectl cordon <node> / kubectl uncordon <node>      # stop/start scheduling on a node
```

## PromQL — the 10 queries from this course

```promql
rate(http_requests_total[5m])                                                # requests/sec, per series
sum(rate(http_requests_total[5m]))                                           # total RPS
100 * sum(rate(http_requests_total{status=~"5.."}[5m])) / sum(rate(http_requests_total[5m]))  # 5xx % (HighHttp5xxRate)
histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket[5m])))          # p95 latency (HighP95Latency)
sum by (namespace) (kube_deployment_status_replicas_unavailable{namespace="app"}) > 0          # missing replicas (ApiReplicasUnavailable)
rate(llm_requests_total{result="error"}[2m])                                  # inference error rate (InferenceUnavailable)
histogram_quantile(0.95, sum by (le) (rate(llm_request_duration_seconds_bucket[5m])))           # inference p95
increase(kube_pod_container_status_restarts_total[5m])                        # restart counter (ContainerRestarting)
sum(rate(llm_tokens_generated_total[5m]))                                     # tokens/sec generated
http_requests_in_progress                                                     # in-flight gauge, right now
```

Rules: `rate()` before aggregation on counters; `sum by (le)` before `histogram_quantile`; never average a quantile.

## docker — the 10 for this lab

```bash
docker compose -f docker/compose.yaml up -d --build db db-init api frontend   # the whole stack
docker compose -f docker/compose.yaml ps / logs -f api        # status, then tail one service
docker compose -f docker/compose.yaml down -v                 # full teardown incl. db volume
docker build -f docker/Dockerfile -t incident-api:1.0.0 .     # multi-stage build
docker images | grep incident                                 # size check: basic vs optimized
docker run --rm incident-api:ci python -c "import app.main"   # the CI smoke test, locally
docker exec -it <container> sh                                # inside a running container
docker inspect <container> | grep -i oom                      # OOMKilled? state lives here
docker system df / docker system prune                        # disk accounting on the 6 GB colima VM
kind load docker-image incident-api:1.0.0 --name lab          # image into the kind cluster, no registry
```

## helm

```bash
helm lint helm/incident-platform                                        # static checks (CI gate)
helm template dev helm/incident-platform -f helm/incident-platform/values-dev.yaml   # render, no cluster
helm upgrade -i dev helm/incident-platform -n app -f helm/incident-platform/values-dev.yaml  # install or upgrade
helm history -n app dev && helm rollback -n app dev 1                   # look, then roll back to rev 1
helm get values -n app dev / helm list -n app                           # effective values; what exists
helm uninstall -n app dev                                               # out
```

## Kustomize

```bash
kubectl kustomize kustomize/overlays/dev       # render (same as kustomize build)
kubectl apply -k kustomize/overlays/dev        # apply rendered overlay
kubectl diff -k kustomize/overlays/prod        # what's about to change
```

## terraform (in terraform/local/)

```bash
terraform init          # providers (hashicorp/kubernetes ~> 2.37)
terraform plan -out=tf.plan    # diff, saved for review
terraform apply tf.plan        # apply exactly what was reviewed
terraform plan -detailed-exitcode    # 0/1/2 — the drift check scripts/verify.sh uses
terraform destroy       # everything in state, in order — think first
```

## istioctl — what this repo uses

```bash
istioctl install --set profile=default -y                    # scripts/istio-setup.sh line 1
istioctl version --short                                     # used to fetch matching kiali/prometheus addons
istioctl analyze -n app                                      # config hygiene before/after applying CRDs
istioctl proxy-config routes -n istio-system deploy/istio-ingressgateway   # what the gateway actually serves
istioctl proxy-config clusters -n app <pod>                  # subsets/endpoints — canary debugging
istioctl dashboard kiali                                     # traffic graph (addon installed by istio-setup.sh)
```

Quick canary memory: `make canary-90-10` applies 90/10, `make canary-test` measures it over 200 requests, `make istio-reset` back to 100% v1.
