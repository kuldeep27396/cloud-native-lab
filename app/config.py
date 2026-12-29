"""Runtime configuration: plain env vars, no extra deps."""
import os


def _flag(name: str, default: bool = False) -> bool:
    return os.environ.get(name, str(default)).lower() in ("1", "true", "yes", "on")


APP_NAME = os.environ.get("APP_NAME", "incident-api")
APP_VERSION = os.environ.get("APP_VERSION", "1.0.0")
COMMIT_SHA = os.environ.get("COMMIT_SHA", "dev")
DATABASE_URL = os.environ.get("DATABASE_URL", "sqlite:///./dev.db")
INFERENCE_URL = os.environ.get("INFERENCE_URL", "http://localhost:8090/v1")
LLM_MODEL = os.environ.get("LLM_MODEL", "qwen")
LLM_TIMEOUT_SECONDS = float(os.environ.get("LLM_TIMEOUT_SECONDS", "10"))
LOG_LEVEL = os.environ.get("LOG_LEVEL", "INFO")

# Lab-only fault toggles. Never set these outside a lab.
BREAK_READINESS = _flag("LAB_BREAK_READINESS")
SLOW_DB_SECONDS = float(os.environ.get("LAB_SLOW_DB_SECONDS", "0"))
INFERENCE_FAIL = _flag("LAB_INFERENCE_FAIL")

# Optional OpenTelemetry export target, e.g. http://otel-collector:4318
OTEL_ENDPOINT = os.environ.get("OTEL_EXPORTER_OTLP_ENDPOINT", "")
