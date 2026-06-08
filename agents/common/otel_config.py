"""
OpenTelemetry 공통 설정 모듈
MAF 에이전트에서 Azure Monitor(Application Insights)로 텔레메트리를 전송하기 위한 공통 설정.
Traces + Metrics + LLM 자동 계측을 포함합니다.
"""

import os
import logging
from opentelemetry import trace, metrics
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from opentelemetry.sdk.metrics import MeterProvider
from opentelemetry.sdk.metrics.export import PeriodicExportingMetricReader
from opentelemetry.sdk.resources import Resource, SERVICE_NAME
from opentelemetry.semconv.resource import ResourceAttributes
from azure.monitor.opentelemetry.exporter import (
    AzureMonitorTraceExporter,
    AzureMonitorMetricExporter,
)

logger = logging.getLogger(__name__)

_llm_instrumented = False


def configure_telemetry(
    service_name: str = "foundry-agent",
    enable_sensitive_data: bool = False,
) -> trace.Tracer:
    """OpenTelemetry 트레이서 및 메트릭을 구성하고 트레이서를 반환합니다.

    TracerProvider(분산 트레이싱)와 MeterProvider(메트릭 집계)를 모두 설정하며,
    Azure Monitor(Application Insights)로 내보냅니다.

    Args:
        service_name: 서비스 이름 (트레이스에 태깅)
        enable_sensitive_data: True 시 프롬프트/응답 데이터 기록 (주의: PII 노출 위험)

    Returns:
        구성된 OpenTelemetry Tracer
    """
    connection_string = os.environ.get("APPLICATIONINSIGHTS_CONNECTION_STRING")
    if not connection_string:
        raise EnvironmentError(
            "APPLICATIONINSIGHTS_CONNECTION_STRING 환경 변수가 설정되지 않았습니다."
        )

    if enable_sensitive_data:
        os.environ["OTEL_AGENT_FRAMEWORK_SENSITIVE_DATA_ENABLED"] = "true"
        logger.warning("민감 데이터 기록이 활성화되었습니다. 프로덕션에서는 비활성화를 권장합니다.")

    resource = Resource.create({
        SERVICE_NAME: service_name,
        ResourceAttributes.DEPLOYMENT_ENVIRONMENT: os.environ.get("ENVIRONMENT", "dev"),
    })

    # --- Traces ---
    tracer_provider = TracerProvider(resource=resource)
    trace_exporter = AzureMonitorTraceExporter(connection_string=connection_string)
    tracer_provider.add_span_processor(BatchSpanProcessor(trace_exporter))
    trace.set_tracer_provider(tracer_provider)

    # --- Metrics ---
    metric_exporter = AzureMonitorMetricExporter(connection_string=connection_string)
    metric_reader = PeriodicExportingMetricReader(
        metric_exporter, export_interval_millis=60_000
    )
    meter_provider = MeterProvider(resource=resource, metric_readers=[metric_reader])
    metrics.set_meter_provider(meter_provider)

    logger.info(f"OpenTelemetry 설정 완료 (Traces + Metrics): service={service_name}")
    return trace.get_tracer(service_name)


def instrument_llm(enable_content_tracing: bool = False) -> None:
    """OpenAI/Azure OpenAI 클라이언트에 자동 계측을 적용합니다.

    GenAI 시맨틱 컨벤션에 따라 LLM 호출의 span과 메트릭을 자동 생성합니다.
    - gen_ai.client.operation.duration (Histogram)
    - gen_ai.client.token.usage (Histogram)
    - 프롬프트/응답 내용 (enable_content_tracing=True 시)

    Args:
        enable_content_tracing: True 시 프롬프트/응답 내용을 span 이벤트로 기록
    """
    global _llm_instrumented
    if _llm_instrumented:
        return

    try:
        from opentelemetry.instrumentation.openai_v2 import OpenAIInstrumentor

        OpenAIInstrumentor().instrument(
            enrich_token_usage=True,
            enable_content_tracing=enable_content_tracing,
        )
        _llm_instrumented = True
        logger.info(
            f"OpenAI 자동 계측 활성화 (content_tracing={enable_content_tracing})"
        )
    except ImportError:
        logger.warning(
            "opentelemetry-instrumentation-openai-v2 패키지가 설치되지 않았습니다. "
            "LLM 자동 계측을 사용하려면 패키지를 설치하세요."
        )


def configure_maf_telemetry():
    """MAF 내장 OpenTelemetry 설정을 활성화합니다.
    환경 변수 기반 zero-code 계측 방식.
    """
    try:
        from agent_framework.observability import configure_otel_providers
        configure_otel_providers(enable_sensitive_data=False)
        logger.info("MAF OpenTelemetry providers 설정 완료")
    except ImportError:
        logger.warning("agent_framework 패키지가 설치되지 않았습니다. 수동 OTel 설정을 사용하세요.")
