# 시나리오 05: 멀티 에이전트 분산 트레이싱

## 목적
멀티 에이전트 파이프라인(Researcher → Analyst → Writer)에서
분산 트레이싱을 통한 전체 흐름 추적과 병목 식별을 검증

## 사전 조건
- `agents/multi-agent/orchestrator.py` 실행 가능 상태
- Application Insights 연결 완료

## 테스트 절차

### Step 1: 멀티 에이전트 실행
```bash
cd agents/multi-agent
python orchestrator.py
```

### Step 2: E2E Transaction 추적
1. App Insights → **Transaction Search** → operation_Id로 필터링
2. 전체 파이프라인 Span 계층 확인:
   ```
   multi-agent-workflow (Root)
   ├── agent-step-research
   │   ├── createThread
   │   ├── createMessage
   │   └── createAndProcessRun → LLM Call
   ├── agent-step-analysis
   │   ├── createThread
   │   ├── createMessage
   │   └── createAndProcessRun → LLM Call
   └── agent-step-writing
       ├── createThread
       ├── createMessage
       └── createAndProcessRun → LLM Call
   ```

### Step 3: Application Map 확인
1. App Insights → **Application Map**
2. 에이전트 간 의존성 그래프 확인
3. 각 노드의 평균 레이턴시와 에러율 확인

### Step 4: Foundry Portal 확인
1. Foundry Portal → Agent Monitoring Dashboard
2. 각 에이전트(researcher, analyst, writer)의 개별 실행 확인
3. 에이전트 간 컨텍스트 전달 흐름 확인

## 검증 포인트

| # | 항목 | 도구 | 기대 결과 |
|---|------|------|-----------|
| 1 | Trace 연결 | App Insights | 단일 operation_Id로 3 에이전트 연결 |
| 2 | 단계별 레이턴시 | App Insights | 각 에이전트 단계의 개별 소요시간 |
| 3 | 병목 식별 | Application Map | 가장 느린 에이전트 단계 식별 |
| 4 | 토큰 분배 | KQL | 에이전트별 토큰 사용량 비교 |
| 5 | 에러 전파 | App Insights | 한 에이전트 실패 시 후속 에이전트 영향 추적 |

## 분석 쿼리
```kql
// 멀티에이전트 파이프라인 단계별 성능 비교
AppDependencies
| where AppRoleName == "multi-agent-orchestrator"
| where Name startswith "agent-step-"
| extend agentRole = replace_string(Name, "agent-step-", "")
| summarize 
    AvgDuration = avg(DurationMs),
    P95Duration = percentile(DurationMs, 95),
    AvgTokens = avg(toint(Properties["gen_ai.usage.total_tokens"]))
  by agentRole
| order by AvgDuration desc
```
