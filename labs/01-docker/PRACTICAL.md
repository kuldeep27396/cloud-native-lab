# 01 — Docker: practical lab

All commands from the repo root (`/Users/kuldeep/cloud-native-lab`).
Prereqs: `make doctor` passes, colima running, compose stack down (`make down`).

## 1. Build both images and compare sizes

This builds the deliberately-bad `Dockerfile.basic` and the real multi-stage
`docker/Dockerfile`, then loads both into kind if the cluster exists.

```bash
make docker-build
```

```text
~==> basic image (teaching comparison)
~[+] Building …  exporting to image
~==> optimized image
~incident-api  basic   abc123  ~1.25GB
~incident-api  1.0.0   def456  ~180MB
~incident-api  2.0.0   def456  ~180MB
```

**Predict:** before scrolling, which Dockerfile line costs the most space —
`FROM python:3.13` vs `FROM python:3.13-slim`, or the pip install? Then check
which layers differ:

```bash
docker history incident-api:basic | head -8
docker history incident-api:1.0.0 | head -8
```

Expect the basic image's base (`python:3.13`) plus a big `RUN pip install`
layer, and the optimized image to be dominated by the copied `.venv`. Note:
`1.0.0` and `2.0.0` share the same image ID — `scripts/build-images.sh` tags the
same bytes twice; the "version" is an env var, not a rebuild.

## 2. Bring up the compose stack

```bash
make docker-up
```

```text
~[+] Running 4/4 … container lab-db-1 Healthy … container lab-api-1 Started
~ compose ready
```

**Predict:** why does compose wait for `db` to be *healthy* before starting
`api`? (Look at `depends_on.condition` in `docker/compose.yaml`.) What would
happen without it — the api would crash on first query or retry?

Verify the endpoints (container port 8080 → host `localhost:8080`):

```bash
curl -sf http://localhost:8080/readyz && echo " ready"
curl -s http://localhost:8080/version
```

```text
~ ready
~{"app":"incident-api","version":"1.0.0","commit":"dev"}
```

## 3. Full end-to-end check + Postgres persistence

```bash
make docker-test
```

```text
~docker: PASS
```

Now prove the database is not the container. Create an incident, tear the stack
down, bring it back, and check the row survived:

```bash
curl -sf -X POST http://localhost:8080/incidents \
  -H 'content-type: application/json' -d '{"title":"persistence check"}'
docker compose -f docker/compose.yaml down
docker compose -f docker/compose.yaml up -d db db-init api frontend && sleep 5
docker volume ls | grep db-data
```

```text
~localhost_db-data
```

The named volume `db-data` outlived `compose down`. Delete it explicitly
(`down -v`) and the data is gone — that's the one command to fear in prod.

## 4. Look inside a running container

**Predict:** will `docker exec` into a container work with `apt`, and will
`whoami` print `root`? (Read `docker/Dockerfile` first.)

```bash
docker exec -it $(docker ps -qf name=lab-api-1) sh -c 'whoami; id -u; ps aux | head -3'
```

```text
~app
~10001
~PID 1: /app/.venv/bin/python …/uvicorn app.main:app …
```

The app runs as UID 10001, not root. Also notice: no package cache, no `pip`,
no build tools — they lived in the `deps` stage and were never copied out.

## 5. Optional: the AI compose overlay

```bash
make docker-ai
```

This adds the `inference` service on host port `8090` and wires
`INFERENCE_URL=http://inference:8080/v1` into the api. Skip it if the model
isn't downloaded yet (module 09 covers it).

## 6. Shut down

```bash
make down
```

## Done when

- [ ] You can state the size ratio basic:optimized and name the layer that causes it.
- [ ] `make docker-test` prints `docker: PASS`.
- [ ] An incident you created survived `compose down` + `up`.
- [ ] `whoami` inside the api container printed `app`, not `root`.

## At work this week

Take one service your team builds and run it with a non-root user plus a
multi-stage build. If the pipeline doesn't enforce it, open the PR yourself —
it's usually 5 lines and shrinks both image size and CVE surface.
