# 01 · Docker — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. Two containers start from the same image without shared storage. A creates `/tmp/note.txt`. Where can you read it immediately?

- **A.** In both containers
- **B.** Only in A
- **C.** In any new container using the image
- **D.** In B after restarting it

<details>
<summary>Check answer 1</summary>

**B.** A writes to its own writable layer. B and future containers still see the unchanged image layers.

</details>

## 2. The tags `1.0.0` and `2.0.0` show the same local image ID. What follows?

- **A.** Two API processes are running
- **B.** The tags must use separate disk space for every layer
- **C.** Both tags refer to the same local image
- **D.** The containers must have identical environment variables

<details>
<summary>Check answer 2</summary>

**C.** A tag is a name. The build script assigns a second name to the same image. Runtime environment variables can still differ.

</details>

## 3. Only `app/main.py` changed. Which build order lets Docker reuse the dependency installation?

- **A.** Copy all source before installing dependencies
- **B.** Disable the build cache
- **C.** Copy the lockfile and project metadata, install dependencies, then copy `app/`
- **D.** Install dependencies on every container start

<details>
<summary>Check answer 3</summary>

**C.** The dependency step can reuse its cached result when its preceding inputs stay unchanged. Copying application code earlier would invalidate that step.

</details>

## 4. The build stage includes `uv`. Why can the final image run without copying the `uv` binary?

- **A.** The final stage copies the prepared virtual environment and runs Uvicorn from it
- **B.** The final image mounts the builder as a volume
- **C.** Compose installs `uv` when the API starts
- **D.** Docker shares every stage at runtime

<details>
<summary>Check answer 4</summary>

**A.** The builder installs dependencies into `.venv`. The runtime stage copies that directory and places its executables on `PATH`.

</details>

## 5. Which part of the Compose stack keeps incident rows when the database container is removed and recreated under the same project?

- **A.** The API image tag
- **B.** The port mapping
- **C.** The named `db-data` volume
- **D.** The database health check

<details>
<summary>Check answer 5</summary>

**C.** PostgreSQL writes its data directory to a named volume that survives ordinary `compose down`. Removing volumes with `down -v` would erase that data.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
