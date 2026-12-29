# 01 — Docker: containers, images, layers

[Course](../README.md) / [01 · Docker](README.md) / **1 of 3 · Theory**

## The problem this solves

The Incident API needs Python and a particular set of dependencies. How can a
teammate run it without first recreating your Python setup?

An **image** packages the application, its dependencies and startup instructions.
A **container** is an instance created from the image. Start two containers and
each gets its own writable layer above the shared, read-only image layers.
Writing `/tmp/note.txt` inside one container changes only its layer unless
you explicitly mount shared storage there.

A tag such as `incident-api:1.0.0` names an image. Two tags can point to the
same image ID. [The build script](../../scripts/build-images.sh) does exactly
that so you can compare runtime settings without changing the application code.
[Compose](../../docker/compose.yaml) runs the API, database and frontend together.

## How it works internally

The lab runs Linux containers. On a Mac, Colima provides a Linux VM. Its
containers share the Linux kernel and use these mechanisms:

- **Namespaces** — what the process can *see*. PID namespace: it gets its own
  process IDs starting at 1. Mount namespace: its own filesystem root (the
  image). Network namespace: its own interfaces and ports. UTS: its own hostname.
- **cgroups** — how much it may *use*, including CPU time and memory.
- **Union/overlay filesystem** — the image is a stack of read-only **layers**,
  built by filesystem changes. At runtime a thin writable layer sits on top.
  Layers are content-addressed and shared: two images built from
  `python:3.13-slim` store the base layers once.

```
        container                                    container
  ┌───────────────────────┐                  ┌───────────────────────┐
  │ writable layer        │                  │ writable layer        │
  ├───────────────────────┤                  ├───────────────────────┤
  │ COPY app ./app        │ ◄ layer          │ pip install ... (fat) │
  ├───────────────────────┤   shared with    ├───────────────────────┤
  │ COPY .venv            │   other images   │ libpython, pip, curl… │
  ├────────── base: python:3.13-slim ────────┴───────────────────────┤
  │             host kernel (namespaces + cgroups)                   │
  └──────────────────────────────────────────────────────────────────┘
```

The order of build instructions matters for cache and size. Copy
`pyproject.toml + uv.lock` first, install deps, *then* copy source: code edits
don't invalidate the expensive dependency layer.

**Multi-stage builds** exploit this separation: a `deps` stage compiles the
virtualenv, then the final stage copies only `/app/.venv` and `app/`. The
compiler headers, pip caches, and uv binary never reach the shipped image.
Compare `docker/Dockerfile` (multi-stage, uv, non-root) with
`docker/Dockerfile.basic` (single stage, full `python:3.13`, root) — same app,
wildly different attack surface and size.

## How this maps to the repo and to a platform team

In this repo, `docker/Dockerfile` is the artifact everything downstream
consumes: compose builds it locally, `scripts/build-images.sh` tags it
`incident-api:1.0.0` and loads it into kind. The OCI deployment uses a commit
tag from GitHub Container Registry. Compose (`docker/compose.yaml`, `docker/compose.ai.yaml`)
is the local stand-in for the cluster: api on `localhost:8080`, frontend on
`localhost:8081`, Postgres with a named volume `db-data` so data survives
restarts.

At a company, the platform team owns exactly this layer: base images (patched,
scanned, slim), Dockerfile conventions (non-root, pinned digests, layer-cache
hints), the CI build pipeline, and the registry. App teams write Dockerfiles
that extend the platform base; the platform team owns what happens when a base
CVE drops.

## Vocabulary

- **Image** — immutable, layered filesystem + metadata (entrypoint, env, user).
- **Container** — an instance of an image. Its writable layer survives a stop
  and restart of the same container and disappears when the container is removed.
- **Layer** — one instruction's diff; cached and shared between images.
- **Registry** — where images live between build and run (Docker Hub, GHCR, ECR).
- **Tag vs digest** — tag is mutable (`:latest` lies), digest `sha256:…` is the
  content.
- **Multi-stage build** — build deps in one stage, copy only results to a clean
  final stage.
- **.dockerignore** — keeps `.git`, `node_modules`, secrets out of the build
  context (faster builds, smaller layers, fewer accidents).
- **Non-root** — `USER app` so a container escape doesn't start as host root.
- **Named volume** — Docker-managed directory that outlives the container
  (`db-data` here).
- **Healthcheck** — image-level liveness probe (`HEALTHCHECK`, or compose's
  `healthcheck:`); Kubernetes replaces this with probes.
- **Build cache** — reused layers keyed by instruction; invalidated the moment
  any input changes.

---

**[Next: 2 · Multiple-choice questions →](MCQ.md)**
