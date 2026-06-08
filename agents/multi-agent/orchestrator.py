"""
시나리오: 멀티 에이전트 오케스트레이션 (MAF + Python + Foundry)
여러 에이전트가 협업하는 시나리오에서 분산 트레이싱과 상관 분석을 검증합니다.
"""

import os
import logging
from dotenv import load_dotenv
from opentelemetry import trace

load_dotenv()

try:
    from agent_framework.observability import configure_otel_providers
    configure_otel_providers(enable_sensitive_data=False)
except ImportError:
    from common.otel_config import configure_telemetry
    configure_telemetry(service_name="multi-agent-orchestrator")

# LLM 자동 계측 (OpenAI/Azure OpenAI 호출 자동 추적)
from common.otel_config import instrument_llm
instrument_llm()

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)
tracer = trace.get_tracer("multi-agent-orchestrator")

AGENT_CONFIGS = [
    {
        "name": "researcher",
        "instructions": "You are a research agent. Find and summarize relevant information.",
        "role": "research",
    },
    {
        "name": "analyst",
        "instructions": "You are an analysis agent. Analyze data and provide insights.",
        "role": "analysis",
    },
    {
        "name": "writer",
        "instructions": "You are a writing agent. Create well-structured reports from analysis.",
        "role": "writing",
    },
]


async def run_multi_agent_workflow():
    """멀티 에이전트 워크플로우를 실행합니다.
    Researcher → Analyst → Writer 순서로 파이프라인 실행.
    """
    from azure.identity import DefaultAzureCredential
    from azure.ai.projects import AIProjectClient

    credential = DefaultAzureCredential()
    project_client = AIProjectClient(
        credential=credential,
        endpoint=os.environ["AZURE_AI_PROJECT_ENDPOINT"],
    )

    with tracer.start_as_current_span("multi-agent-workflow") as workflow_span:
        workflow_span.set_attribute("agent.count", len(AGENT_CONFIGS))
        workflow_span.set_attribute("workflow.type", "pipeline")

        agents = {}
        for config in AGENT_CONFIGS:
            agent = project_client.agents.create_agent(
                model=os.environ.get("AZURE_OPENAI_DEPLOYMENT", "gpt-51"),
                name=f"obs-test-{config['name']}",
                instructions=config["instructions"],
            )
            agents[config["role"]] = agent
            logger.info(f"Agent created: {config['name']} ({agent.id})")

        topic = "Azure AI Foundry의 Observability 기능과 엔터프라이즈 적용 방안"
        pipeline_context = ""

        # 파이프라인 실행: Research → Analysis → Writing
        pipeline_steps = [
            ("research", f"다음 주제를 조사해주세요: {topic}"),
            ("analysis", "앞선 조사 결과를 분석하고 핵심 인사이트를 도출해주세요:\n{context}"),
            ("writing", "분석 결과를 바탕으로 요약 보고서를 작성해주세요:\n{context}"),
        ]

        for step_role, prompt_template in pipeline_steps:
            agent = agents[step_role]
            prompt = prompt_template.format(context=pipeline_context)

            with tracer.start_as_current_span(f"agent-step-{step_role}") as step_span:
                step_span.set_attribute("agent.role", step_role)
                step_span.set_attribute("agent.id", agent.id)

                try:
                    thread = project_client.agents.create_thread()
                    project_client.agents.create_message(
                        thread_id=thread.id, role="user", content=prompt
                    )
                    run = project_client.agents.create_and_process_run(
                        thread_id=thread.id, agent_id=agent.id
                    )

                    step_span.set_attribute("run.status", run.status)
                    if hasattr(run, "usage") and run.usage:
                        step_span.set_attribute("gen_ai.usage.total_tokens", run.usage.total_tokens)

                    # 결과를 다음 단계 컨텍스트로 전달
                    messages = project_client.agents.list_messages(thread_id=thread.id)
                    if messages.data:
                        pipeline_context = messages.data[0].content[0].text.value

                    logger.info(f"Step [{step_role}] completed: {run.status}")
                except Exception as e:
                    step_span.set_status(trace.StatusCode.ERROR, str(e))
                    step_span.record_exception(e)
                    logger.error(f"Step [{step_role}] failed: {e}")
                    break

        # 정리
        for role, agent in agents.items():
            project_client.agents.delete_agent(agent.id)
        logger.info("All agents deleted. Workflow complete.")


if __name__ == "__main__":
    import asyncio
    asyncio.run(run_multi_agent_workflow())
