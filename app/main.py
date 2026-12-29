"""Incident API: CRUD + probes + metrics + AI summary."""
import logging
import socket
import time

from fastapi import FastAPI, HTTPException, Response
from prometheus_client import Counter, Gauge, Histogram, generate_latest
from pydantic import BaseModel, Field
from sqlalchemy import text

from app import config, database, llm, telemetry

logging.basicConfig(level=config.LOG_LEVEL, format="%(levelname)s %(name)s %(message)s")

REQUESTS = Counter(
    "http_requests_total", "HTTP requests", ["method", "path", "status"]
)
LATENCY = Histogram(
    "http_request_duration_seconds", "HTTP request latency", ["path"],
    buckets=(0.01, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10),
)
IN_FLIGHT = Gauge("http_requests_in_progress", "Requests in progress")
INCIDENTS_CREATED = Counter("incidents_created_total", "Incidents created")
DB_ERRORS = Counter("database_errors_total", "Database operation errors")
LLM_REQUESTS = Counter("llm_requests_total", "Inference calls", ["result"])
LLM_LATENCY = Histogram("llm_request_duration_seconds", "Inference call latency")
LLM_TOKENS = Counter("llm_tokens_generated_total", "Approx generated tokens (words)")

app = FastAPI(title=config.APP_NAME, version=config.APP_VERSION)
telemetry.maybe_instrument(app)


@app.middleware("http")
async def metrics_middleware(request, call_next):
    IN_FLIGHT.inc()
    start = time.perf_counter()
    response = await call_next(request)
    path = request.url.path
    LATENCY.labels(path=path).observe(time.perf_counter() - start)
    REQUESTS.labels(method=request.method, path=path, status=response.status_code).inc()
    IN_FLIGHT.dec()
    return response


class IncidentIn(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    description: str = ""
    severity: str = Field(default="sev3", pattern="^sev[1-5]$")


class IncidentPatch(BaseModel):
    status: str | None = Field(default=None, pattern="^(open|investigating|mitigated|resolved)$")


def get_session():
    return database.SessionLocal()


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.get("/readyz")
def readyz():
    if config.BREAK_READINESS:
        raise HTTPException(503, "readiness broken by LAB_BREAK_READINESS")
    try:
        with database.engine.connect() as conn:
            conn.execute(text("SELECT 1"))
    except Exception as exc:
        DB_ERRORS.inc()
        raise HTTPException(503, f"database not ready: {exc}") from exc
    return {"status": "ready"}


@app.get("/version")
def version():
    return {
        "app": config.APP_NAME,
        "version": config.APP_VERSION,
        "commit": config.COMMIT_SHA,
        "hostname": socket.gethostname(),
    }


@app.post("/incidents", status_code=201)
def create_incident(body: IncidentIn):
    inc = database.Incident(**body.model_dump())
    with get_session() as s:
        s.add(inc)
        s.commit()
        s.refresh(inc)
    INCIDENTS_CREATED.inc()
    return inc.as_dict()


@app.get("/incidents")
def list_incidents():
    if config.SLOW_DB_SECONDS:
        time.sleep(config.SLOW_DB_SECONDS)
    with get_session() as s:
        return [i.as_dict() for i in s.query(database.Incident).order_by(database.Incident.id).all()]


@app.get("/incidents/{incident_id}")
def get_incident(incident_id: int):
    with get_session() as s:
        inc = s.get(database.Incident, incident_id)
    if not inc:
        raise HTTPException(404, "incident not found")
    return inc.as_dict()


@app.patch("/incidents/{incident_id}")
def update_incident(incident_id: int, body: IncidentPatch):
    with get_session() as s:
        inc = s.get(database.Incident, incident_id)
        if not inc:
            raise HTTPException(404, "incident not found")
        if body.status:
            inc.status = body.status
        s.commit()
        s.refresh(inc)
    return inc.as_dict()


@app.post("/incidents/{incident_id}/summary")
def summarize(incident_id: int, response: Response):
    if config.INFERENCE_FAIL:
        LLM_REQUESTS.labels(result="error").inc()
        raise HTTPException(503, "inference disabled by LAB_INFERENCE_FAIL")
    with get_session() as s:
        inc = s.get(database.Incident, incident_id)
        if not inc:
            raise HTTPException(404, "incident not found")
    start = time.perf_counter()
    try:
        summary = llm.summarize_incident(inc.title, inc.description)
    except llm.InferenceError as exc:
        LLM_REQUESTS.labels(result="error").inc()
        raise HTTPException(503, f"inference unavailable: {exc}") from exc
    finally:
        LLM_LATENCY.observe(time.perf_counter() - start)
    LLM_REQUESTS.labels(result="success").inc()
    LLM_TOKENS.inc(len(summary.split()))
    with get_session() as s:
        db_inc = s.get(database.Incident, incident_id)
        db_inc.summary = summary
        s.commit()
        s.refresh(db_inc)
    return db_inc.as_dict()


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type="text/plain; version=0.0.4")
