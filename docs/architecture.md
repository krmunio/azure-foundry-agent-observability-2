# 아키텍처 설계: Azure Foundry Agent Observability

## 1. 시스템 개요

Azure AI Foundry에서 MAF(Microsoft Agent Framework) 기반 에이전트를 구축하고,
OpenTelemetry를 통해 텔레메트리를 수집하여 Azure Monitor 생태계(Application Insights, Log Analytics, Azure Monitor)로 전송합니다.
이를 통해 성능·보안·비용·품질을 통합적으로 관측합니다.

## 2. 아키텍처 다이어그램

```mermaid
graph TB
    subgraph "Azure AI Foundry"
        SA[Single Agent<br/>MAF + Python]
        MA[Multi-Agent<br/>Orchestrator]
        SA --> |OTel SDK| OTEL[OpenTelemetry<br/>Collector]
        MA --> |OTel SDK| OTEL
    end

    subgraph "Azure Monitor Ecosystem"
        OTEL --> AI[Application Insights]
        AI --> LAW[Log Analytics<br/>Workspace]
        
        AzMon[Azure Monitor] --> |Metrics| LAW
        AzMon --> |Alerts| AG[Action Groups]
        
        DiagSet[Diagnostic Settings] --> LAW
    end

    subgraph "Visualization"
        LAW --> Grafana[Azure Managed Grafana<br/>Dashboard ID: 24039]
        LAW --> WB[Azure Workbooks]
        AI --> FP[Foundry Portal<br/>Agent Monitoring Dashboard]
    end

    subgraph "Azure Resources (Monitored)"
        AOAI[Azure OpenAI Service]
        KV[Key Vault]
        Storage[Storage Account]
        CosmosDB[Cosmos DB]
    end

    SA --> AOAI
    MA --> AOAI
    MA --> CosmosDB
    AOAI --> |Diagnostic Logs| DiagSet
    KV --> |Diagnostic Logs| DiagSet
    Storage --> |Diagnostic Logs| DiagSet
```

## 3. 데이터 흐름

### 3.1 텔레메트리 수집 경로

| 소스 | 수집 방식 | 대상 |
|------|-----------|------|
| Agent 코드 (MAF) | OpenTelemetry SDK | Application Insights |
| Azure OpenAI | Diagnostic Settings | Log Analytics Workspace |
| Key Vault | Diagnostic Settings | Log Analytics Workspace |
| Foundry Project | Built-in Telemetry | Foundry Portal Dashboard |
| Azure Monitor Metrics | Platform Metrics | Azure Monitor / Grafana |

### 3.2 관측 데이터 유형

```
┌─────────────────────────────────────────────────────────────┐
│                    OpenTelemetry Signals                     │
├──────────────┬──────────────────┬───────────────────────────┤
│   Traces     │    Metrics       │     Logs                  │
│              │                  │                           │
│ - Agent Runs │ - Token Usage    │ - Agent Reasoning Steps   │
│ - Tool Calls │ - Latency (P50/  │ - Error Details           │
│ - LLM Calls  │   P95/P99)      │ - Prompt/Completion Data  │
│ - Workflow   │ - Request Count  │ - Security Events         │
│   Steps      │ - Error Rate     │ - Audit Trail             │
│ - MCP Calls  │ - Cost ($)       │                           │
└──────────────┴──────────────────┴───────────────────────────┘
```

## 4. 컴포넌트 설계

### 4.1 Agent Layer

| 컴포넌트 | 기술 | 역할 |
|----------|------|------|
| Single Agent | MAF + Python | 단일 에이전트 기본 시나리오 |
| Multi-Agent Orchestrator | MAF + Python | 다중 에이전트 협업 시나리오 |
| OTel Config | OpenTelemetry Python SDK | 공통 텔레메트리 설정 |

### 4.2 Observability Layer

| 컴포넌트 | 역할 | 주요 사용 사례 |
|----------|------|---------------|
| Application Insights | APM + Distributed Tracing | 에이전트 트레이싱, 성능 분석 |
| Log Analytics Workspace | 중앙 로그 저장소 + KQL 분석 | 커스텀 쿼리, 장기 보관, 상관 분석 |
| Azure Monitor | 메트릭 + 알림 | 실시간 알림, SLA 모니터링 |
| Grafana | 통합 대시보드 | 한 화면 통합 뷰 |
| Workbooks | Azure 네이티브 리포트 | 상세 분석 리포트 |
| Foundry Portal | 에이전트 전용 대시보드 | 에이전트 실행 상세, 평가 결과 |

### 4.3 Infrastructure Layer

| 리소스 | 용도 |
|--------|------|
| Azure OpenAI Service | LLM 추론 엔진 |
| Azure AI Foundry Project | 에이전트 호스팅 및 관리 |
| Key Vault | 시크릿 관리 |
| Storage Account | 에이전트 파일 저장 |
| Cosmos DB | 멀티에이전트 상태 관리 (선택) |

## 5. 보안 아키텍처

### 5.1 ID 및 접근 제어

- **Managed Identity**: 에이전트 → Azure 리소스 접근 시 MI 사용 (키 없음)
- **Entra Agent ID**: Foundry 에이전트별 고유 ID 부여, 접근 패턴 추적
- **RBAC**: 최소 권한 원칙 적용
  - `Monitoring Reader`: 대시보드 조회
  - `Log Analytics Reader`: KQL 쿼리 실행
  - `Grafana Viewer`: Grafana 대시보드 조회

### 5.2 보안 모니터링 대상

| 항목 | 수집 방법 | 알림 조건 |
|------|-----------|-----------|
| Key Vault 접근 로그 | Diagnostic Settings → LAW | 비정상 접근 패턴 감지 |
| Azure OpenAI API Key 목록 조회 | Activity Log → Alert | KeyListSecrets 작업 발생 |
| 에이전트 권한 변경 | Entra ID 감사 로그 | 역할 변경 감지 |
| 프롬프트 인젝션 시도 | App Insights Custom Events | 의심스러운 입력 패턴 |
| 과도한 토큰 사용 | Azure Monitor Metrics | 임계값 초과 |
| Content Safety 위반 | Foundry Content Filtering | 유해 콘텐츠 감지 |

## 6. ADR (Architecture Decision Records)

### ADR-001: 텔레메트리 수집 표준으로 OpenTelemetry 채택

**상태**: 승인됨

**컨텍스트**: MAF 에이전트의 분산 트레이싱, 메트릭, 로그를 통합 수집해야 함.

**결정**: OpenTelemetry(OTel) Python SDK를 표준으로 채택.

**대안**:
- Application Insights SDK 직접 사용 → 벤더 종속
- 커스텀 로깅 → 표준화 부재

**결과**:
- (+) 벤더 중립적, Azure Monitor 외 Grafana/Jaeger 등으로도 내보내기 가능
- (+) MAF 기본 지원 (configure_otel_providers)
- (-) OTel 학습 곡선 존재

---

### ADR-002: 통합 대시보드로 Azure Managed Grafana 선택

**상태**: 승인됨

**컨텍스트**: Log Analytics, App Insights, Azure Monitor 메트릭을 한 화면에서 확인 필요.

**결정**: Azure Managed Grafana + 미리 빌드된 AI Foundry 대시보드(ID: 24039) 활용.

**대안**:
- Azure Workbooks만 사용 → Log Analytics 쿼리 기반이라 메트릭 통합이 제한적
- Power BI → 실시간성 부족
- Foundry Portal → 에이전트 전용이라 인프라 메트릭 미포함

**결과**:
- (+) 멀티 데이터소스 지원 (Log Analytics + Azure Monitor + App Insights)
- (+) 미리 빌드된 AI Foundry 대시보드 존재
- (-) Azure Managed Grafana 리소스 추가 비용 발생
