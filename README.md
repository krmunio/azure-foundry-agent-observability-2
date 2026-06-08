# Azure Foundry Agent Observability Lab

Azure AI Foundry 기반 에이전트의 Observability 테스트 시나리오 모음.  
MAF(Microsoft Agent Framework) + Python + Foundry를 활용하여 에이전트를 구축하고,  
Log Analytics, Azure Monitor, Application Insights, Grafana 등을 통해 종합적인 모니터링·보안·성능 관리를 검증합니다.

## 📁 프로젝트 구조

```
azure-foundry-agent-observability/
├── README.md
├── Dockerfile                   # Multi-stage (single-agent / multi-agent)
├── .github/workflows/
│   ├── ci.yml                   # CI: Lint, Test, Docker Build
│   └── cd.yml                   # CD: Infra → Build → Deploy (Container Apps)
├── docs/
│   ├── architecture.md          # 전체 아키텍처 및 옵저버빌리티 설계
│   ├── observability-matrix.md  # 도구별 관측 영역 매트릭스
│   └── constraints.md           # 포털 제약사항 및 도구별 한계
├── infra/
│   ├── main.bicep               # Azure 리소스 프로비저닝 (IaC)
│   └── parameters.json          # ├── AI Foundry Hub/Project
│                                # ├── Azure OpenAI + Model Deployment
│                                # ├── Log Analytics + App Insights
│                                # ├── Azure Managed Grafana
│                                # ├── Cosmos DB (Serverless)
│                                # ├── Container Apps Environment + Apps
│                                # ├── Key Vault, Storage
│                                # ├── Diagnostic Settings (전 리소스)
│                                # └── Alert Rules + Action Group
├── agents/
│   ├── common/
│   │   ├── otel_config.py       # OpenTelemetry 공통 설정
│   │   └── requirements.txt     # Python 의존성
│   ├── single-agent/
│   │   └── agent.py             # 단일 에이전트 샘플
│   └── multi-agent/
│       └── orchestrator.py      # 멀티 에이전트 오케스트레이션
├── observability/
│   ├── log-analytics/queries/   # KQL 쿼리 모음
│   ├── app-insights/queries/    # App Insights KQL 쿼리
│   ├── azure-monitor/alerts/    # 알림 규칙 (ARM/Bicep)
│   ├── grafana/
│   │   └── dashboard.json       # Grafana 커스텀 대시보드
│   └── workbooks/
│       └── agent-overview.json  # Azure Workbook 템플릿
├── scenarios/                   # 7개 테스트 시나리오
├── scripts/
│   └── deploy.sh                # 원클릭 전체 배포 스크립트
└── tests/
    └── test_agent_telemetry.py  # 텔레메트리 검증 테스트
```

## 🚀 Quick Start

### 방법 1: 원클릭 배포 (스크립트)
```bash
# 인프라 + 이미지 빌드 + Container Apps 배포까지 한번에
./scripts/deploy.sh my-rg-name eastus2
```

### 방법 2: GitHub Actions (CI/CD)
1. GitHub Secrets 설정:
   - `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` (OIDC)
   - `ALERT_EMAIL` (알림 수신 이메일)
2. `main` 브랜치에 push → CI/CD 자동 실행

### 방법 3: 수동 배포
```bash
# 1. 인프라 프로비저닝
az deployment group create \
  --resource-group <rg-name> \
  --template-file infra/main.bicep \
  --parameters infra/parameters.json

# 2. 컨테이너 이미지 빌드
docker build --target single-agent -t my-acr.azurecr.io/single-agent:latest .
docker build --target multi-agent -t my-acr.azurecr.io/multi-agent:latest .

# 3. Container Apps 배포
az containerapp update --name agentobs-single-agent -g <rg-name> --image my-acr.azurecr.io/single-agent:latest

# 4. 로컬 실행 (개발용)
pip install -r agents/common/requirements.txt
python agents/single-agent/agent.py
```

## 🔗 참고 자료

- [Azure AI Foundry - Agent Monitoring Dashboard](https://learn.microsoft.com/en-us/azure/foundry/observability/how-to/how-to-monitor-agents-dashboard)
- [MAF Python Observability Samples](https://github.com/microsoft/agent-framework/tree/main/python/samples/02-agents/observability)
- [Grafana AI Foundry Dashboard (ID: 24039)](https://grafana.com/grafana/dashboards/24039-ai-foundry/)
- [OpenTelemetry + Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/app/opentelemetry-enable)
