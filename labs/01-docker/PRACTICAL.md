# 01 — Docker: practical lab

[Course](../README.md) / [01 · Docker](README.md) / **3 of 3 · Practical**

Run from the repo root. Check `make doctor` and start Colima if needed.
Use a disposable lab stack. Avoid deleting any volumes that contain data you need.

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

### Test the first quiz question

Predict whether the second container can read the first container's file.
Each `docker run` below creates a separate container without a shared volume.

```bash
docker run --rm incident-api:1.0.0 sh -c 'echo hello > /tmp/note.txt && cat /tmp/note.txt'
docker run --rm incident-api:1.0.0 sh -c 'test ! -e /tmp/note.txt && echo "Separate writable layer"'
```

Expect `hello`, then `Separate writable layer`. The `--rm` flag removes each
container on exit. In exercise 3, compare this result with database files on
a named volume.

## 2. Bring up the compose stack

```bash
make docker-up
```

```text
~[+] Running 4/4 … container docker-db-1 Healthy … container docker-api-1 Started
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
incident_id=$(curl -fsS -X POST http://localhost:8080/incidents \
  -H 'content-type: application/json' -d '{"title":"persistence check"}' | jq -er '.id')
echo "Record this ID before stopping the stack: $incident_id"
```

Once you have a numeric ID, continue in the same terminal:

```bash
docker compose -f docker/compose.yaml down
make docker-up
curl -fsS "http://localhost:8080/incidents/${incident_id:?create an incident first}" | jq '{id,title}'
docker volume ls | grep db-data
```

```text
~{"id": 2, "title": "persistence check"}
~local    docker_db-data
```

Check that the ID matches your recorded value. The named volume `db-data`
outlived `compose down`. Delete it explicitly
(`down -v`) and the data is gone — that's the one command to fear in prod.

## 4. Look inside a running container

**Predict:** which user and command will you see? Read `USER` and `CMD` in
[the Dockerfile](../../docker/Dockerfile) first.

```bash
docker compose -f docker/compose.yaml exec -T api sh -c 'whoami; id -u; tr "\000" " " </proc/1/cmdline; echo'
```

```text
~app
~10001
~/app/.venv/bin/python …/uvicorn app.main:app …
```

The app runs as UID 10001. The last line reads the startup command for PID 1
directly from Linux's `/proc` filesystem, so it also works on slim images without `ps`.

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

---

[← Review MCQs](MCQ.md) · [Course map](../README.md) · **[Next: 02 · Kubernetes core →](../02-kubernetes-core/README.md)**
