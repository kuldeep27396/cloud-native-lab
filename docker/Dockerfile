# syntax=docker/dockerfile:1
FROM python:3.13-slim AS deps
WORKDIR /app
COPY --from=ghcr.io/astral-sh/uv:0.10.3 /uv /uvx /bin/
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project

FROM python:3.13-slim
WORKDIR /app
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PATH="/app/.venv/bin:$PATH"
COPY --from=deps /app/.venv /app/.venv
COPY app ./app
RUN useradd -r -u 10001 app && chown -R app /app
# numeric UID: Kubernetes runAsNonRoot can only *verify* numeric users
USER 10001
ARG COMMIT_SHA=dev
ENV COMMIT_SHA=$COMMIT_SHA
EXPOSE 8080
HEALTHCHECK --interval=10s --timeout=3s --retries=3 \
    CMD python -c "import urllib.request;urllib.request.urlopen('http://127.0.0.1:8080/healthz')"
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8080"]
