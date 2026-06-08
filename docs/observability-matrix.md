# Observability Matrix: 도구별 관측 영역 구분

## 📊 도구별 역할 매트릭스

각 Azure 관측 도구가 담당하는 영역을 명확히 구분합니다.

### 한눈에 보기

| 관측 영역 | Log Analytics Workspace | Application Insights | Azure Monitor | Foundry Portal | Grafana | Workbook |
|-----------|:-:|:-:|:-:|:-:|:-:|:-:|
| **에이전트 트레이싱** | ◯ (저장) | ● (수집+분석) | - | ● (전용 뷰) | ◯ (시각화) | ◯ |
| **LLM 호출 추적** | ◯ | ● | - | ● | ◯ | ◯ |
| **토큰 사용량** | ◯ | ● | ● (메트릭) | ● | ● | ◯ |
| **비용 추적** | ◯ (KQL) | ◯ | ● | - | ● | ● |
| **레이턴시 (P50/P95/P99)** | ◯ | ● | ● | ◯ | ● | ◯ |
| **에러율/예외** | ◯ | ● | ● (알림) | ◯ | ● | ◯ |
| **인프라 메트릭** | ◯ | - | ● | - | ● | ◯ |
| **보안 이벤트** | ● | ◯ | ● (알림) | - | ◯ | ● |
| **감사 로그** | ● | - | - | - | - | ● |
| **실시간 알림** | - | ● (Smart Detection) | ● | - | ● | - |
| **평가 결과 (Quality)** | ◯ | ◯ | - | ● | - | ◯ |
| **프롬프트/응답 데이터** | ◯ | ● (Trace) | - | ● | - | - |
| **멀티에이전트 흐름** | ◯ | ● (E2E Txn) | - | ● | ◯ | ◯ |

> ● = 주요 도구 (Primary), ◯ = 보조/연동 가능 (Secondary), - = 미지원

---

## 🔍 도구별 상세 역할

### 1. Log Analytics Workspace (LAW)

**핵심 역할**: 중앙 로그 저장소 + KQL 기반 심층 분석

**고유 강점**:
- 모든 Azure 리소스의 Diagnostic Logs 통합 저장
- KQL을 통한 자유로운 상관 분석 (cross-resource correlation)
- 장기 보관 (최대 730일, Archive 시 최대 12년)
- Sentinel 연동 시 보안 분석(SIEM) 가능

**관리해야 하는 로그**:
```
✅ Azure OpenAI Diagnostic Logs (RequestResponse, Audit)
✅ Key Vault Diagnostic Logs (AuditEvent)
✅ Storage Account Diagnostic Logs
✅ Foundry Project Activity Logs
✅ Entra ID Sign-in / Audit Logs
✅ NSG Flow Logs (네트워크 보안)
✅ Custom Agent Logs (OTel → App Insights → LAW)
```

**대표 쿼리 예시**:
```kql
// 에이전트별 일간 토큰 사용량 추이
AppTraces
| where Properties has "gen_ai"
| extend agentId = tostring(Properties["agent.id"])
| extend tokens = toint(Properties["gen_ai.usage.total_tokens"])
| summarize DailyTokens = sum(tokens) by agentId, bin(TimeGenerated, 1d)
| render timechart
```

---

### 2. Application Insights

**핵심 역할**: APM + 분산 트레이싱 + AI 에이전트 전용 분석

**고유 강점**:
- OpenTelemetry 네이티브 수집 (Traces, Metrics, Logs)
- End-to-End Transaction View (에이전트 → 도구 → LLM 전체 흐름)
- Smart Detection (자동 이상 탐지)
- Application Map (서비스 의존성 시각화)
- Live Metrics Stream (실시간 디버깅)

**활용 영역**:
```
✅ 에이전트 실행 트레이스 (Span 단위)
✅ LLM 호출 상세 (모델, 토큰, 레이턴시)
✅ Tool 호출 추적 (성공/실패, 소요시간)
✅ 예외 및 에러 분석 (stack trace 포함)
✅ 사용자 세션 상관 분석
✅ 성능 병목 식별 (Dependency tracking)
✅ 프롬프트/응답 내용 기록 (sensitive data 설정 시)
```

**대표 쿼리 예시**:
```kql
// 에이전트 실행별 E2E 레이턴시 분포
dependencies
| where type == "Azure.AI.Inference"
| summarize P50=percentile(duration, 50),
            P95=percentile(duration, 95),
            P99=percentile(duration, 99)
  by bin(timestamp, 1h)
| render timechart
```

---

### 3. Azure Monitor

**핵심 역할**: 플랫폼 메트릭 + 알림 + 자동 조치

**고유 강점**:
- Azure 리소스 플랫폼 메트릭 (CPU, 메모리, 요청 수 등)
- 알림 규칙 (Metric / Log / Activity Log 기반)
- Action Groups 연동 (이메일, SMS, Webhook, Logic App)
- Autoscale 트리거
- 서비스 상태(Service Health) 모니터링

**활용 영역**:
```
✅ Azure OpenAI 메트릭 (AzureOpenAIRequests, TokenTransaction, TTLB)
✅ 리소스 가용성 및 상태 메트릭
✅ 임계값 기반 알림 (토큰 폭증, 에러율 급증, 레이턴시 초과)
✅ Activity Log 알림 (키 접근, 역할 변경 등 보안 이벤트)
✅ 비용 알림 (예산 임계값)
✅ 자동 조치 (장애 시 자동 복구 등)
```

**알림 규칙 예시**:
| 알림 | 유형 | 조건 | 심각도 |
|------|------|------|--------|
| 토큰 사용량 급증 | Metric Alert | TokenTransaction > 100K/hour | Sev 2 |
| API 에러율 증가 | Metric Alert | HTTP 5xx > 5%/5min | Sev 1 |
| API Key 접근 감지 | Activity Log Alert | listKeys operation | Sev 4 |
| 에이전트 응답 지연 | Metric Alert | Avg Latency > 30s | Sev 2 |
| 일일 비용 초과 | Budget Alert | Daily cost > $50 | Sev 3 |

---

### 4. Foundry Portal (Agent Monitoring Dashboard)

**핵심 역할**: 에이전트 전용 운영 대시보드

**고유 강점** (다른 도구로 대체 불가):
```
⚠️ Foundry Portal에서만 가능한 것:
✅ 에이전트 실행 단계별 상세 뷰 (reasoning steps)
✅ 에이전트 평가 결과 (Quality/Safety evaluator scores)
✅ Content Filtering 결과 확인
✅ 에이전트 배포 상태 관리
✅ Continuous Evaluation 설정 및 결과 확인
✅ 프롬프트/응답 drill-down (에이전트 컨텍스트 포함)
```

---

### 5. Azure Managed Grafana

**핵심 역할**: 멀티소스 통합 대시보드

**고유 강점**:
- 여러 데이터소스(LAW, Azure Monitor, App Insights) 통합 시각화
- AI Foundry 전용 프리빌트 대시보드 (ID: 24039)
- 커스텀 패널 및 알림 설정
- 팀 공유 및 협업 기능

**추천 대시보드 구성**:
```
Row 1: Overview
  - 총 에이전트 실행 수 | 평균 레이턴시 | 에러율 | 총 토큰 사용량

Row 2: Performance
  - 모델별 레이턴시 (P50/P95/P99) | 토큰 사용 추이 | 요청량 추이

Row 3: Cost & Efficiency
  - 일간 비용 추이 | 에이전트별 비용 비교 | 토큰 효율성

Row 4: Security
  - 보안 이벤트 타임라인 | Key Vault 접근 로그 | 비정상 패턴 감지

Row 5: Quality
  - 에이전트 평가 점수 추이 | 에러 유형 분포 | Content Safety 위반
```

---

### 6. Azure Workbooks

**핵심 역할**: Azure 네이티브 상세 분석 리포트

**고유 강점**:
- Log Analytics 데이터 기반 인터랙티브 리포트
- 파라미터화된 필터링 (시간 범위, 에이전트, 모델)
- 코드 없이 시각화 구성
- Azure Portal 내에서 공유 가능

**추천 Workbook 구성**:
- 에이전트 운영 현황 (Overview)
- 보안 감사 리포트 (Security Audit)
- 비용 분석 리포트 (Cost Analysis)
- 장애 분석 리포트 (Incident Analysis)
