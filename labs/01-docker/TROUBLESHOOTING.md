# 01 — Docker: troubleshooting

## Case 1 — `make docker-up` → `curl: (7) Failed to connect to localhost:8080`

**Diagnostic path**

```bash
make doctor                       # is colima/docker up?
docker compose -f docker/compose.yaml ps
docker compose -f docker/compose.yaml logs api --tail=20
```

**Root cause.** Almost always one of: the `db` container hasn't passed its
healthcheck yet (look for `lab-db-1  Healthy` — it isn't there), `depends_on`
fired but the first request came before uvicorn bound, or an old compose api is
still holding 8080 from a previous `make down`-less session.

## Case 2 — Build fails: `failed to solve: ... uv sync` / lock error

**Diagnostic path**

```bash
git status pyproject.toml uv.lock
docker build -f docker/Dockerfile --progress=plain . 2>&1 | tail -20
```

**Root cause.** `uv.lock` is stale or you edited `pyproject.toml` without
locking. Regenerate with `uv lock` (see `.github/workflows/ci.yaml`, which runs
`uv lock --locked`). If the error is at `docker/setup-buildx-action` in CI only,
the local build works and it's a runner/cache issue, not your Dockerfile.

## Case 3 — `kind create cluster` works but `make deploy` can't pull the image

**Diagnostic path**

```bash
docker images | grep incident-api
| grep incident-api   # was the image built?
kind get clusters
kubectl -n app describe pod -l app=api | grep -A5 Events
```

**Root cause.** The image exists on your host but not inside kind's nodes —
`kind load` never ran or ran against a cluster that no longer exists
(`make cluster-multi` recreates it). Re-run `make docker-build` (the script
loads when `kind get clusters` reports `lab`).

## Case 4 — Image runs but writes fail: `Permission denied` in a file the app writes

**Diagnostic path**

```bash
docker exec -it $(docker ps -qf name=lab-api-1) id
docker exec -it $(docker ps -qf name=lab-api-1) ls -la /app
```

**Root cause.** `USER app` is UID 10001; the source tree was copied as root and
the app tried to write somewhere it doesn't own. Either `chown` at build time
(what `docker/Dockerfile` does) or mount a writable volume. Never debug this by
running as root — fix ownership.

## Case 5 — `docker-test` fails at `/metrics` or `POST /incidents`

**Diagnostic path**

```bash
curl -s http://localhost:8080/readyz
docker compose -f docker/compose.yaml exec db pg_isready -U postgres
docker compose -f docker/compose.yaml logs db --tail=20
```

**Root cause.** Postgres isn't ready when the api's first real query hits,
because `db-init` finished before `db` was truly healthy or the volume was
initialized with different credentials (`down -v` clears it). This is the exact
flakiness `depends_on: condition: service_healthy` exists to erase.

## Case 6 — `docker images` shows images, but `kind load` says nodes exist yet the pod is `ImagePullBackOff`

**Diagnostic path**

```bash
kind get clusters
kind load docker-image incident-api:1.0.0 --name lab
kubectl -n app get pods -l app=api
kubectl -n app describe pod <pod> | grep -A8 Events
```

**Root cause.** The cluster was recreated after `build-images.sh` loaded, so the
node store is empty. Load after every `make cluster-*`. Also check
`imagePullPolicy` — `IfNotPresent` works with a local image, `Always` forces a
registry pull that will fail.

## Case 7 — `docker compose up` fails with port 8081 already allocated

**Diagnostic path**

```bash
lsof -i :8081 -sTCP:LISTEN
docker ps -a | grep frontend
make down
```

**Root cause.** A previous compose stack (or a stray local nginx/another lab)
holds 8081. `make down` is the cleanup; if that doesn't release it, kill the
PID from `lsof`. Don't "fix" it by changing the frontend port — the whole course
maps `:8081`.
