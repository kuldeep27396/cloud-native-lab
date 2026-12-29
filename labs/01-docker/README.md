# 01 — Docker: containers, images, layers

## The problem this solves

Before containers you had three bad options. Run everything on one host and pray
the versions don't conflict ("it works on my laptop, prod has Python 3.9").
Give every app its own virtual machine and accept a full guest OS — gigabytes of
disk, minutes of boot, ~10–20% CPU burned on hardware emulation — per app. Or
maintain golden machine images with config management and discover drift six
months later.

Containers give you the isolation of a VM's filesystem and process tree with the
weight of a plain process: no guest kernel, no boot, startup in milliseconds.
The image is a shippable artifact — the exact same bytes run on your laptop, in
CI, and on the cluster. `docker/compose.yaml` extends this to *groups* of
containers (api + Postgres + frontend) with one file and one command.

## How it works internally

Containers are not small VMs. They are ordinary Linux processes boxed in by two
kernel features:

- **Namespaces** — what the process can *see*. PID namespace: it gets its own
  process IDs starting at 1. Mount namespace: its own filesystem root (the
  image). Network namespace: its own interfaces and ports. UTS: its own hostname.
- **cgroups** — how much it may *use*. CPU quota, memory ceiling, pids. When a
  container is "OOMKilled" it's the cgroup memory limit firing, not a
  Container law of physics.
- **Union/overlay filesystem** — the image is a stack of read-only **layers**,
  one per Dockerfile instruction. At runtime a thin writable layer sits on top.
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

Because each instruction is a layer, ordering matters for cache and size. Copy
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
`incident-api:1.0.0` and loads it into kind, and every Kubernetes manifest
references that tag. Compose (`docker/compose.yaml`, `docker/compose.ai.yaml`)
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
- **Container** — a running process created from an image; its writable layer
  dies with it.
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
