from opentelemetry import trace
from opentelemetry.sdk.trace import TracerProvider

from voice_pipeline import telemetry


def test_does_nothing_without_an_endpoint(monkeypatch):
    monkeypatch.delenv("OTEL_EXPORTER_OTLP_ENDPOINT", raising=False)
    telemetry.configure()
    assert not isinstance(trace.get_tracer_provider(), TracerProvider)
