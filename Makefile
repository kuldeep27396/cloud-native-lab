SHELL := bash
.DEFAULT_GOAL := help
CLUSTER ?= lab

help: ## list all targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | sort | \
	  awk 'BEGIN{FS=":.*?## "}{printf "  %s\033[36m%-18s\033[0m %s\n", "", $$1, $$2}'

# ---------- environment ----------
doctor: ## check tools, versions, cluster reachability
	@scripts/doctor.sh

setup: ## install tools, start colima, create kind cluster
	@scripts/setup.sh

# ---------- app & tests ----------
test: ## fast unit tests (sqlite)
	uv sync --dev && uv run pytest -q

lint: ## python syntax + template sanity
	uv run python -m compileall -q app tests

# ---------- docker ----------
docker-build: ## build basic + optimized images, show size diff
	@scripts/build-images.sh

docker-up: ## compose: api + db + frontend
	docker compose -f docker/compose.yaml up -d --build db db-init api frontend && \
	  sleep 5 && curl -sf http://localhost:8080/readyz && echo " compose ready"

docker-test: docker-up ## verify compose end to end
	curl -sf -X POST http://localhost:8080/incidents -H 'content-type: application/json' -d '{"title":"compose test"}' | grep -q '"id"'
	curl -sf http://localhost:8080/metrics | grep -q http_requests_total
	@echo "docker: PASS"

docker-ai: ## compose + local LLM inference
	docker compose -f docker/compose.yaml -f docker/compose.ai.yaml up -d --build

down: ## stop compose, kill port-forwards
	-@docker compose -f docker/compose.yaml -f docker/compose.ai.yaml down
	-@kill $$(cat /tmp/lab-api-pf.pid 2>/dev/null) 2>/dev/null
	@rm -f /tmp/lab-api-pf.pid

# ---------- kubernetes core ----------
cluster-multi: ## (re)create 3-node cluster
	-kind delete cluster --name $(CLUSTER)
	kind create cluster --config cluster/kind-multi.yaml

cluster-single: ## (re)create 1-node cluster (heavy labs)
	-kind delete cluster --name $(CLUSTER)
	kind create cluster --config cluster/kind-single.yaml

deploy: ## build, load, deploy core stack with raw manifests
	@scripts/build-images.sh && scripts/deploy-core.sh

verify: ## verify core deployment
	@scripts/verify.sh core

# ---------- module exercises ----------
helm-test: ## chart lint/render/install/rollback
	@scripts/verify.sh helm

kustomize-test: ## render all overlays
	@scripts/verify.sh kustomize

terraform-test: ## validate/apply/drift-check local namespace infra
	@scripts/verify.sh terraform

ARGO_CORE ?= gitops/core
argocd-core: ## install the headless Argo CD controllers
	kubectl create ns argocd --dry-run=client -o yaml | kubectl apply -f -
	kubectl apply --server-side -n argocd -l 'app.kubernetes.io/name notin (applicationsets.argoproj.io,argocd-applicationset-controller)' -k $(ARGO_CORE)

gitops-up: argocd-core ## install Argo CD Core + git mirror + Application
	kubectl rollout status -n argocd statefulset/argocd-application-controller --timeout=300s
	kubectl apply -f gitops/git-server.yaml
	kubectl rollout status -n argocd deploy/git-server --timeout=120s
	@scripts/gitops-push.sh
	kubectl apply -f gitops/application.yaml

gitops-test: ## check Argo CD sync health
	kubectl -n argocd get applications
	kubectl wait -n argocd application/incident-platform-dev --for=jsonpath='{.status.sync.status}'=Synced --timeout=300s
	@kubectl -n argocd get applications

monitoring-up: ## install prometheus+grafana+alertmanager stack
	@scripts/monitoring-setup.sh

monitoring-test: ## verify monitoring
	@scripts/verify.sh monitoring

istio-up: ## install istio + kiali, expose gateway on :80
	@scripts/istio-setup.sh

istio-baseline: ## sidecar injection + v1/v2 both versions
	@scripts/istio-baseline.sh

canary-90-10: ## split traffic 90/10
	kubectl apply -f istio/traffic-management/canary.yaml

canary-test: ## measure the observed split (200 requests)
	@scripts/canary-test.sh 200

istio-reset: ## back to 100% v1
	kubectl apply -f istio/gateway/virtual-service.yaml

mtls-strict: ## require mTLS in app ns
	kubectl apply -f istio/security/peer-authentication-strict.yaml
	kubectl apply -f istio/security/authorization-policy.yaml

mtls-off: ## back to permissive
	-kubectl delete -n app peerauthentication api-strict authorizationpolicy api-policy

ai-up: ## download model, build, load, deploy inference
	@scripts/ai-setup.sh

policy-up: ## install Gatekeeper + admission constraints (module 11)
	@scripts/policy-setup.sh

policy-test: ## verify constraints exist and deny violations
	@scripts/verify.sh policy

secrets-up: ## install ESO + backend: make secrets-up PROVIDER=akeyless (default vault)
	@scripts/secrets-setup.sh $(PROVIDER)

secrets-test: ## verify ESO synced the target secret
	@scripts/verify.sh secrets

ai-test: ## real inference + evaluation through the API
	@scripts/verify.sh ai
	uv run python ai-platform/evaluation.py http://localhost:8080

# ---------- failure drills ----------
break: ## usage: make break SCN=wrong-image
	@scripts/break.sh $(SCN)

recover: ## usage: make recover SCN=wrong-image
	@scripts/recover.sh $(SCN)

# ---------- reports & shutdown ----------
verify-all: ## full board (runs every module that is installed)
	@scripts/verify.sh all

nuke: ## delete kind cluster + compose + colima remains under your control
	-kind delete cluster --name $(CLUSTER)
	-@docker compose -f docker/compose.yaml -f docker/compose.ai.yaml down -v
