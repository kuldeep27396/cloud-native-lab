"""OpenTelemetry wiring. No-op unless OTEL_EXPORTER_OTLP_ENDPOINT is set."""
from app import config


def maybe_instrument(app) -> None:
    if not config.OTEL_ENDPOINT:
        return
    try:
        from opentelemetry import trace
        from opentelemetry.sdk.resources import Resource
        from opentelemetry.sdk.trace import TracerProvider
        from opentelemetry.sdk.trace.export import SimpleSpanProcessor
        from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
        from opentelemetry.instrumentation.fastapi import FastAPIInstrumentor

        provider = TracerProvider(resource=Resource.create({"service.name": config.APP_NAME}))
        provider.add_span_processor(SimpleSpanProcessor(OTLPSpanExporter()))
        trace.set_tracer_provider(provider)
        FastAPIInstrumentor.instrument_app(app)
    except ImportError:
        # The otel dependency group is optional; labs install it with `uv sync --all-extras`.
        return
