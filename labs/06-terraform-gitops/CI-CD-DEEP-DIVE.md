# CI/CD line by line — the real push-to-deploy loop

This is the deep-dive companion to Module 06 (Weekend 2) and the Capstone.
Everything below references files that exist in this repo:

- `.github/workflows/deploy.yaml` — test → build amd64 + arm64 → GHCR → manifest bump
- `.github/workflows/ci.yaml` — fast checks on every push/PR
- `gitops/application-github.yaml` — Argo CD watches this GitHub repo

Read this BEFORE running the module 06 practical. Then do the break-exercises in
Part 8 — each one produces a failure you must explain.

---

## Part 1 — deploy.yaml, every block explained

### The trigger

```yaml
on:
  push:
    branches: [main]
```
- Runs only when a commit lands on `main`. PRs are handled by `ci.yaml` instead.
- Why split them? Cheap fast checks (ci) on every branch; expensive deploy only
  on merge. Companies add `tags: ['v*']` here when releases are tag-driven.
- Edge case: the manifest-bump job ALSO pushes to main. Without protection, that
  would re-trigger this workflow → infinite loop. We end the bump commit message
  with `[skip ci]` — GitHub honors that keyword for push-triggered workflows.
  (It is NOT honored for `workflow_run`/`repository_dispatch` triggers — a classic
  "why is it looping" question.)

### Permissions — the block people forget

```yaml
permissions:
  contents: write   # bump-manifest git-pushes a commit
  packages: write   # build-push uploads to ghcr.io
```
- Since Feb 2023, `GITHUB_TOKEN` is **read-only by default** in new repos. Without
  this block: git push fails with `403`, GHCR push fails with
  `denied: permission_denied`. This is the single most common GHCR-on-Actions
  failure on Stack Overflow.
- Principle: grant per-workflow, not repo-wide. A stolen `GITHUB_TOKEN` in the
  deploy workflow can then only touch packages + code — not administer the repo.

### Job 1: test — the gate

```yaml
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: astral-sh/setup-uv@v6
      - run: uv sync --dev
      - run: uv run pytest -q
```
- `runs-on: ubuntu-latest` — a GitHub-hosted VM. Public repos: free, unlimited.
  Private repos burn minutes (2,000/mo free) — that's why companies self-host
  runners for heavy builds.
- Every job starts from a **fresh VM**. Nothing persists between jobs — that's why
  each job re-checks-out. (Caching exists: `actions/cache`, or buildx's
  `cache-from/cache-to: gha` which we should add when builds feel slow.)
- If tests fail, everything downstream (`needs:`) is skipped. The DAG is
  `test → build-push → bump-manifest`.

### Job 2: build-push — why QEMU exists in our pipeline

```yaml
      - uses: docker/setup-qemu-action@v3
      - uses: docker/setup-buildx-action@v3
```
- The selected GitHub runner and Oracle E2 Micros use **x86_64**. Building
  `linux/arm64` on x86 uses **QEMU emulation** — the same trick Docker Desktop
  uses on Apple Silicon.
- Known costs (this is a real interview topic): QEMU builds run 2–8× slower and
  can OOM on large builds — the docker/setup-qemu-action issue tracker is full of
  "30 minutes instead of 5". For a ~150MB FastAPI image it's fine (~3–6 min).
  The fixes, in order of preference: native arm runners, multi-stage caching,
  building on the target arch in CI, or splitting heavy steps (model download!)
  out of the image build.
- A1 and Apple Silicon use arm64. Buildx publishes one image index with both
  architectures. Containerd selects the matching image on each node. Check
  `kubectl get nodes -L kubernetes.io/arch` before diagnosing pull failures.

```yaml
      - uses: docker/login-action@v3
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}
      - uses: docker/build-push-action@v6
        with:
          context: .
          file: docker/Dockerfile
          platforms: linux/amd64,linux/arm64
          build-args: COMMIT_SHA=${{ github.sha }}
          push: true
          tags: |
            ghcr.io/${{ github.repository_owner }}/incident-api:sha-${{ github.sha }}
            ghcr.io/${{ github.repository_owner }}/incident-api:latest
```
- `GITHUB_TOKEN` is injected per-run; no PAT, no secrets file. For anything
  *outside* this repo (another repo's package, a cloud), you'd need a PAT or
  better: OIDC federation (`permissions: id-token: write`) — how modern CI talks
  to clouds without long-lived keys.
- `ARG COMMIT_SHA=dev` supplies a local default. `ENV COMMIT_SHA=$COMMIT_SHA`
  keeps the build revision in the image so `/version` can report it at runtime.
- Two tags: `sha-<full-sha>` identifies the build by convention (only a digest
  guarantees immutability); `latest` is a convenience that everyone
  eventually mistrusts ("what does latest even point at now?"). Production rule:
  deploy by digest or sha-tag, never by `latest`.
- GHCR path rule: **everything must be lowercase** (`ghcr.io/owner/name`).
  Mixed-case owners break pushes with confusing auth errors.

### Job 3: bump-manifest — where CI meets GitOps

```yaml
      - uses: actions/checkout@v4
        with: { ref: main }
      - name: Install kustomize
        run: |
          curl -sfL https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2Fv5.8.1/kustomize_v5.8.1_linux_amd64.tar.gz | tar xz -C /tmp
          sudo mv /tmp/kustomize /usr/local/bin/kustomize
      - run: |
          cd kustomize/overlays/prod
          kustomize edit set image \
            incident-api=ghcr.io/${{ github.repository_owner }}/incident-api:sha-${{ github.sha }}
      - run: |
          git config user.name "ci-bot"
          git config user.email "ci-bot@users.noreply.github.com"
          git add kustomize/overlays/prod/kustomization.yaml
          git commit -m "deploy: incident-api sha-${GITHUB_SHA::7} [skip ci]"
          git push
```
- Runners don't ship a standalone `kustomize` binary (kubectl's embedded copy has
  no `edit` verb) — hence the install step. Forgetting this = `kustomize: command
  not found`. Bonus gotcha we hit live: the upstream install script defaults to
  dropping the binary into the **current directory** — and this repo contains a
  `kustomize/` directory → `kustomize exists and is a directory. Remove it first.`
  Fix: download a pinned release tarball into `/usr/local/bin` (also reproducible,
  vs "latest script at master" which can drift under you).
- `kustomize edit set image` rewrites the `images:` block of
  `kustomize/overlays/prod/kustomization.yaml`. This is the GitOps contract:
  **CI never touches the cluster; it only edits Git.** Compare with the
  anti-pattern (CI running `kubectl apply` directly) — no audit trail, no drift
  detection, no rollback-by-revert.
- `git config user.name/email` — commits need an identity; `ci-bot` makes the
  audit log self-explanatory. `${GITHUB_SHA::7}` is bash substring (short SHA).
- **The race condition:** if two PRs merge seconds apart, both bump jobs check
  out the same base commit; the second `git push` gets rejected
  (non-fast-forward). Production fix: retry-with-rebase in the bump job, or
  serialize with a concurrency group:
  ```yaml
  concurrency: { group: deploy, cancel-in-progress: false }
  ```
  We run this alone, so we skip it — but you should be able to name the failure.

## Part 2 — ci.yaml (fast lane)

Same shape, three jobs (app/build/manifests), no deploy. The `manifests` job is
"will this YAML even render": `helm lint`, `helm template`, `kubectl kustomize`
per overlay. It exists because the most annoying CI failure in K8s-land is a
template typo reaching the cluster. We removed the old kubeval action — the
project is dead and its action fails on modern schemas; `kubectl kustomize` +
server-side validation in the cluster is the honest replacement.

## Part 3 — application-github.yaml, field by field

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
```
- An Application is a **CRD** — your first taste of "Kubernetes extends
  Kubernetes". Argo CD's controller reconciles Application objects the same way
  the Deployment controller reconciles pods: desired state = Git, actual = cluster.

```yaml
spec:
  project: incident-lab
```
- The preceding `AppProject` limits `sourceRepos` to this GitHub repo and
  `destinations` to the local `app` namespace. `namespaceResourceWhitelist`
  permits namespaced kinds there. Core had no `default` project on our cluster;
  referencing it produced `InvalidSpecError`.

```yaml
  source:
    repoURL: https://github.com/kuldeep27396/cloud-native-lab.git
    targetRevision: main
    path: kustomize/overlays/oci-micro
```
- Public repo → Argo CD clones anonymously over HTTPS. **The moment you flip the
  repo private, sync dies** with a repo-auth error — you then add a deploy key or
  token as an Argo CD repo credential. (Offline lab equivalent:
  `gitops/application.yaml` + the in-cluster `git://git-server` mirror — same
  mechanics, no internet needed.)
- `targetRevision: main` = track the branch head. Releases pin to a tag instead.

```yaml
  destination:
    server: https://kubernetes.default.svc
    namespace: app
```
- The in-cluster API server. Multi-cluster Argo CD swaps this for a registered
  cluster's endpoint — and then the question "who can touch prod?" becomes RBAC +
  project policy, not vibes.

```yaml
  syncPolicy:
    automated:
      prune: true      # delete cluster resources removed from Git
      selfHeal: true   # revert manual kubectl edits back to Git's version
    retry:
      limit: 3
```
- `prune` + `selfHeal` are what make Git *authoritative*. Delete the Deployment
  with kubectl → Argo recreates it. Edit a replica count by hand → Argo reverts it.
  Demo it in Module 06 — it feels like magic until you've watched it fight you.
- Missing: `syncOptions` for **ServerSideApply** (needed when resources exceed the
  262KB annotation limit or when CRDs validate deeply) and **RespectIgnoreDifferences**
  (see Part 6).

## Part 4 — the whole loop, narrated

1. You push app code → `deploy` starts.
2. `test` runs pytest (sqlite) → green.
3. `build-push` builds native amd64 and emulated arm64 from `docker/Dockerfile`, pushes
   `ghcr.io/...:sha-abc123` + `:latest`.
4. `bump-manifest` rewrites `overlays/prod`'s image tag to that sha, commits
   `[skip ci]`, pushes.
5. Argo CD Core polls GitHub. `oci-micro` imports `../prod`, inherits the
   new image, removes the demo secret and autoscaling resources, and sets
   one replica. A refresh can take several minutes.
6. It diffs desired (Git) vs live (cluster), applies, and reports
   `Healthy/Synced`.
7. The `Sync` hook runs `db-init` in wave 1 after the API and database are
   ready. `BeforeHookCreation` replaces the previous Job because its pod
   template is immutable. Wait for `operationState.phase=Succeeded` too:
   `Healthy` can appear while the job is still running.
8. Compare `/version.commit` with the SHA **inside the image tag**. Argo
   reports the later bot commit containing the tag. See [live checks](../../oracle/README.md).

If any arrow in that chain runs `kubectl apply` on the cluster from CI, you've
left GitOps — that's the architecture question interviewers are really asking.

## Part 5 — what a real company changes (and why)

| Ours | Production | Why |
|---|---|---|
| bump straight to `main` | bump to a **PR**, auto-merge after checks | a human gate on what deploys; protected main |
| one env overlay | dev → staging → prod promotion commits | same image digest promoted, re-built never |
| `GITHUB_TOKEN` everywhere | **OIDC federation** to cloud IAM | no stored cloud credentials at all |
| untested arm64 image | smoke-test container *before* bump | don't ship a broken image to Git |
| plain Deployment | Argo **Rollouts** canary + analysis | automated rollback on metric regression |
| no image metadata | cosign signing + SBOM (syft) | supply-chain audit (SLSA vibe) |
| secrets in Secret manifests (lab) | External Secrets Operator + Vault | nothing sensitive in Git, still declarative |
| Argo CD polling | GitHub webhook → argocd-server | deploys in seconds, not 3 minutes |

## Part 6 — edge cases that will bite you (each is a real ticket)

1. **GHCR packages are PRIVATE by default** even from public repos. First push
   creates the package as private → your cluster's pull fails with
   `ImagePullBackOff ... 401`. Fix: package → Package settings → **Inherit
   visibility from repo** (or add an `imagePullSecret`).
2. **Argo CD OutOfSync forever**: a controller keeps mutating live fields (HPA
   writes `replicas`, Istio injection adds a sidecar, webhooks set defaults).
   Argo diffs those fields as drift → fix with `spec.ignoreDifferences`
   (docs: "Diffing" — you tell Argo which fields aren't yours to manage).
3. **selfHeal vs status fields**: Argo is careful to ignore `.status`, but some
   operators write spec-ish defaults. Same medicine as (2).
4. **Stuck Progressing**: App of Apps with a CRD that has no health-check → Argo
   can't tell "ready" from "hung"; fix = custom Lua health check or
   `argocd app wait` patience. Also: finalizers (`resources-finalizer...`) make
   `argocd app delete` wait on child cleanup — stuck finalizers = stuck everything.
5. **Sync retries**: a failing sync retries with backoff, then Argo *stops* —
   people watch "Progressing" for 20 minutes without reading `operationState.message`.
   Always `kubectl describe application` and read the message, not the phase.
6. **[skip ci] pitfalls**: honored on `push`, ignored on `workflow_run` /
   `repository_dispatch`. If you switch triggers, the loop protection vanishes.
7. **Bump race** (Part 1): non-fast-forward on concurrent merges → concurrency
   group or rebase-retry.
8. **QEMU pain**: 2–8× slower, OOM crashes on big images (see setup-qemu-action
   issues #57/#69). Symptoms: runner kills buildx at random step. Fixes: native
   runners, buildx gha cache, split heavy COPY out of build.
9. **Wrong-arch image**: build amd64, deploy on arm (or vice versa) →
   a missing platform during pull or `exec format error` at startup.
10. **No kustomize binary on runners** → `command not found` in bump job.
11. **Lowercase rule** for GHCR paths (Part 1).
12. **Private-repo flip** silently breaks anonymous Argo CD clone → repo creds.

## Part 7 — ten break/fix exercises (do these on purpose)

1. Delete `permissions:` from deploy.yaml → read the 403 → restore.
2. `kubectl -n app delete deploy api` → watch selfHeal resurrect it; time it.
3. `kubectl -n app scale deploy api --replicas=5` → watch selfHeal revert it.
4. Flip the GHCR package to private → `kubectl rollout restart` on kind with
   GHCR image → diagnose the ImagePullBackOff → restore visibility.
5. Change bump commit message to drop `[skip ci]` → watch the loop → restore.
6. Simulate the race: two manual bump commits in quick succession from two clones.
7. Point a second Application at `kustomize/overlays/dev` on kind → compare drift
   reports for dev vs prod.
8. Add `ignoreDifferences` for `deployments/spec.replicas` → re-run exercise 3 →
   observe selfHeal now ignores it (and reason about which behavior you want).
9. Remove `setup-qemu` and build amd64 → deploy to kind → read `exec format error`.
10. Flip `targetRevision` to a branch → prove Argo tracks *that* head, then revert.

## Part 8 — ten interview questions this module answers

1. Walk me through your push-to-deploy flow. (Narrate Part 4; name the GitOps boundary.)
2. Why does CI bump Git instead of kubectl-applying? (audit, drift, revert-rollback)
3. GHCR push fails 403 in Actions — top two causes? (permissions block, package visibility)
4. How do you deploy to ARM clusters from x86 CI? (buildx+QEMU; costs; alternatives)
5. Two PRs merge together — what breaks in your bump job? (non-fast-forward; concurrency group)
6. Argo CD shows OutOfSync forever — method? (diff, find mutating field, ignoreDifferences)
7. prune vs selfHeal — what does each do? Who wins on a manual edit?
8. Why sha-tags over latest? (immutability, audit, rollback = git revert)
9. Where do secrets live in this design? (ESO/Vault pattern; never in Git)
10. How would you add a canary to this pipeline? (Argo Rollouts + Prometheus analysis, or Istio weights)

## Where this sits in your plan

- Weekend 2, Module 06: run the practical first (make gitops-up etc.), then read
  this doc, then do Part 7 exercises 2, 3, 5 on the live cluster.
- Capstone: the "fix via Git" step of the incident drill IS the bump-commit flow —
  you'll rollback by `git revert`, exactly like production.
