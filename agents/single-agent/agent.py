"""
시나리오: 단일 에이전트 (MAF + Python + Foundry)
기본 트레이싱, 토큰 사용량, 에러 처리를 검증하기 위한 에이전트.
"""

import os
import logging
from dotenv import load_dotenv
from opentelemetry import trace

load_dotenv()

# --- OTel 설정 ---
# 방법 1: MAF 내장 설정 (권장)
try:
    from agent_framework.observability import configure_otel_providers
    configure_otel_providers(
        enable_sensitive_data=os.environ.get("ENABLE_SENSITIVE_DATA", "false").lower() == "true"
    )
except ImportError:
    # 방법 2: 수동 설정
    from common.otel_config import configure_telemetry
    configure_telemetry(service_name="single-agent-demo")

# LLM 자동 계측 (OpenAI/Azure OpenAI 호출 자동 추적)
from common.otel_config import instrument_llm
instrument_llm(enable_content_tracing=os.environ.get("ENABLE_SENSITIVE_DATA", "false").lower() == "true")

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)
tracer = trace.get_tracer("single-agent-demo")


async def run_agent():
    """단일 에이전트를 실행하고 텔레메트리를 생성합니다."""
    from azure.identity import DefaultAzureCredential
    from azure.ai.projects import AIProjectClient

    credential = DefaultAzureCredential()
    project_client = AIProjectClient(
        credential=credential,
        endpoint=os.environ["AZURE_AI_PROJECT_ENDPOINT"],
    )

    with tracer.start_as_current_span("agent-session") as span:
        span.set_attribute("agent.type", "single")
        span.set_attribute("agent.scenario", "basic-tracing")

        # 에이전트 생성
        agent = project_client.agents.create_agent(
            model=os.environ.get("AZURE_OPENAI_DEPLOYMENT", "gpt-51"),
            name="observability-test-agent",
            instructions="You are a helpful assistant for testing observability. "
                         "Respond concisely and include your reasoning steps.",
        )
        logger.info(f"Agent created: {agent.id}")
        span.set_attribute("agent.id", agent.id)

        # 스레드 생성 및 메시지 전송
        thread = project_client.agents.create_thread()

        test_messages = [
            "Azure AI Foundry에서 에이전트 모니터링을 설정하는 방법을 요약해주세요.",
            "OpenTelemetry와 Application Insights의 차이점은?",
            "잘못된_함수()를 호출해주세요.",  # 의도적 에러 유발
        ]

        for msg in test_messages:
            with tracer.start_as_current_span("agent-turn") as turn_span:
                turn_span.set_attribute("input.message", msg[:100])
                try:
                    project_client.agents.create_message(
                        thread_id=thread.id, role="user", content=msg
                    )
                    run = project_client.agents.create_and_process_run(
                        thread_id=thread.id, agent_id=agent.id
                    )
                    turn_span.set_attribute("run.status", run.status)
                    turn_span.set_attribute("run.id", run.id)

                    if hasattr(run, "usage") and run.usage:
                        turn_span.set_attribute("gen_ai.usage.prompt_tokens", run.usage.prompt_tokens)
                        turn_span.set_attribute("gen_ai.usage.completion_tokens", run.usage.completion_tokens)
                        turn_span.set_attribute("gen_ai.usage.total_tokens", run.usage.total_tokens)

                    logger.info(f"Run completed: status={run.status}")
                except Exception as e:
                    turn_span.set_status(trace.StatusCode.ERROR, str(e))
                    turn_span.record_exception(e)
                    logger.error(f"Agent run failed: {e}")

        # 정리
        project_client.agents.delete_agent(agent.id)
        logger.info("Agent deleted. Session complete.")


if __name__ == "__main__":
    import asyncio
    asyncio.run(run_agent())
