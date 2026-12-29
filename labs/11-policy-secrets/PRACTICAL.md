# Module 11 practical — ~90 minutes

[Course](../README.md) / [11 · Policy and secrets](README.md) / **3 of 3 · Practical**

> **Local lab:** Use `kind-lab` for these exercises. Check `kubectl config current-context` before changing cluster resources.

Run everything from the repo root. Prereq: core stack deployed (`make deploy`).

## A. Gatekeeper — policy in the request path

```bash
make policy-up
```

Predict before the last demo command: what will `kubectl apply` of a pod with
`nginx:latest` and no resource requests do, now that two constraints exist?

Expected: the API server **refuses** with a message listing both violations
(`uses :latest`, `must set resources.requests.memory`). Notice the object never
appears in `kubectl get pods` — rejection happens before persistence.

Exercises:
```bash
# 1. see the constraints and their enforcement status
kubectl get k8srequiredresources,k8sdisallowlatest,k8sallowedregistries -o yaml | grep -A2 enforced

# 2. our own deployment PASSES policy (has requests, pinned tag) — prove it:
kubectl -n app apply -f kubernetes/fundamentals/deployment.yaml   # no change = compliant

# 3. break the registry rule: which of these fails and why?
kubectl -n app run reg-test --image=example.com/foo:v1 --restart=Never --dry-run=server
kubectl -n app run reg-test --image=docker.io/library/nginx:1.27 --restart=Never --dry-run=server

# 4. add your own constraint: clone disallow-latest.yaml into a
#    "require label platform.example.com/owner on all Pods" template.
```
`--dry-run=server` matters: it runs the admission chain without creating
anything — the polite way to test policy.

Tear down: `helm uninstall gatekeeper -n gatekeeper-system`.

## B. ESO + Vault (dev-mode) — do this first

```bash
make secrets-up              # provider defaults to vault
```

What the script does, in order: installs ESO → starts Vault dev-mode (in-memory,
fixed token) → **deletes** the manifest-created `postgres-secret` → applies the
`ExternalSecret` → verifies the synced value → restarts the api so it re-reads
env (old processes hold old values!).

Verify and understand each:
```bash
kubectl -n app get externalsecret postgres-secret-eso   # SecretSynced + Ready=True
kubectl -n app get secret postgres-secret -o jsonpath='{.data}' ; echo
kubectl -n app exec deploy/api -- env | grep DATABASE_URL
curl -s localhost:8080/readyz   # via port-forward — app works on the ESO-owned secret

# rotation without re-apply: change the value INSIDE Vault, wait, watch the
# target Secret update. Dev-mode Vault has no CLI persistence, so simulate the
# provider side instead: delete the ExternalSecret and re-apply after editing
# remoteRef key -> proves the direction of control (store -> cluster, never reverse).
```

## C. ESO + Akeyless (SaaS) — the managed path

One-time (console.akeyless.io, free tier):
1. Sign up → **Authentication Methods → API Key** → you get Access ID (`p-…`) + Access Key.
2. **Secrets & Keys → Static Secret** named `/incident-platform`, JSON value:
   `{"POSTGRES_PASSWORD":"lab","DATABASE_URL":"postgresql+psycopg://postgres:lab@postgres:5432/incidents"}`

Then:
```bash
export AKEYLESS_ACCESS_ID=p-xxxxx AKEYLESS_ACCESS_KEY=xxxxx
make secrets-up PROVIDER=akeyless
```
Same verification as B. Note what did NOT change: the app, its deployment, its
chart. Only the `SecretStore` swapped. That's the whole pitch of ESO.

Done-when checklist:
- [ ] can explain mutating vs validating webhook order
- [ ] violated pod rejected with BOTH messages; object never created
- [ ] ExternalSecret shows SecretSynced and the app boots on the ESO-owned Secret
- [ ] can name the KES→ESO succession and why Vault vs Akeyless is a deployment-model choice, not a feature choice

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Finish: interview practice →](../../interview/questions.md)**
