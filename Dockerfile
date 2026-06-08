FROM python:3.12-slim AS base

WORKDIR /app

COPY agents/common/requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

COPY agents/ /app/agents/

ENV PYTHONPATH=/app/agents
ENV PYTHONUNBUFFERED=1

FROM base AS single-agent
CMD ["python", "agents/single-agent/agent.py"]

FROM base AS multi-agent
CMD ["python", "agents/multi-agent/orchestrator.py"]
