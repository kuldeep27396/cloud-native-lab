# 01 — Docker: interview questions

**Q: What is the difference between a container and a virtual machine?**
A VM virtualizes hardware and boots a full guest kernel per machine; a container
is a normal host process isolated by kernel namespaces (what it sees) and
cgroups (what it uses), sharing the host kernel. That's why a container starts
in milliseconds and a VM takes minutes, and why containers can't run a different
OS kernel.

Follow-ups: what does "shared kernel" imply for running Windows containers on
Linux hosts? Which isolation is weaker, and how do you compensate?

**Q: Explain Docker image layers and why the cache matters.**
Every instruction in a Dockerfile produces a read-only layer stacked by a union
filesystem. Builds cache layers keyed by content, so ordering cheap, stable
instructions before expensive, rarely-changing ones (deps before source) is the
single biggest build-time optimization.

Follow-ups: why copy `pyproject.toml` before `app/`? What breaks the cache?

**Q: What does a multi-stage build buy you?**
You build in a fat stage with compilers and package managers, then copy only
the artifacts into a clean final image. The shipped image drops the toolchain,
raying both size and what an attacker inherits after a container escape.

Follow-ups: how does `docker/Dockerfile` use this? Why not just `RUN pip
install && pip uninstall`?

**Q: Why should containers not run as root?**
A process that escapes a root container lands on the host as root (in the
absence of user-namespace remapping). Running as a fixed non-root UID (10001 in
this repo) plus `chown` at build time makes the escape path strictly less
powerful and costs zero runtime overhead.

Follow-ups: what does `runAsNonRoot: true` in Kubernetes enforce?

**Q: Containerized data: why does `docker compose down` not delete the DB?**
Container filesystems are ephemeral by design; the Postgres directory is a
**named volume** mounted from outside the container lifecycle. `down` removes
containers and the network, not volumes; `down -v` removes volumes too.

Follow-ups: what object in Kubernetes plays the named-volume role?

**Q: What's wrong with using the `latest` tag in production?**
`latest` is mutable — two pulls can produce different images, rollbacks become
guesswork, and you can't prove which bytes were running during an incident.
Ship immutable tags or digests; here `incident-api:1.0.0` and `:2.0.0` exist
precisely so releases are addressable.

Follow-ups: how does `imagePullPolicy` interact with ambiguous tags on kind?

**Q: What is a healthcheck and why does compose's differ from Kubernetes'?**
Compose's `healthcheck` gates container ordering (`depends_on: service_healthy`)
so dependents start only after Postgres accepts connections. It is a Docker
primitive; Kubernetes replaces it with startup/readiness/liveness probes.

Follow-ups: which compose feature replaces retries in app code?

**Q: How would you shrink an image that's too big?**
Move to a slim/distroless base, go multi-stage, delete package-manager caches
in the same layer that installs, and audit `.dockerignore`. Measure with
`docker history` — layers, not the final size, tell you where the weight is.

Follow-ups: which single change usually wins the most bytes?

**Q: What does the OCI standardize?**
The OCI specs standardize the image format, its distribution, and the runtime
interface, so Docker, containerd, and CRI-O can consume the same images and
run the same containers. Your `docker build` output isn't "a Docker thing" —
it's a portable fact.

Follow-ups: why does Kubernetes not need Docker installed?

**Q: In `compose.yaml`, why does the api need the database password twice?**
Once for Postgres (`POSTGRES_PASSWORD=lab`) to *create* the credential, once
for the api's `DATABASE_URL` to *use* it. Keeping both in one file is
convenient locally; in production you split authoring from consumption.

Follow-ups: which K8s objects replace each side of that?

**Q: Explain `docker load`, and why the repo uses `kind load` instead.**
`docker load` needs an exported image tarball; `kind load docker-image`
injects the local daemon's image directly into every cluster node's containerd,
skipping the registry. It's how a laptop-built image becomes schedulable
without pushing anywhere.

Follow-ups: what happens if you forget this and `imagePullPolicy: Always`?

**Q: What should be in `.dockerignore`?**
`.git`, test output, virtualenvs, secrets, and anything not needed at build
time. It speeds the build-context upload, shrinks layers, and removes a whole
class of "accidentally shipped a token" bugs.

Follow-ups: how does this interact with build cache invalidation?
