# 시나리오 02: 토큰 사용량 및 비용 추적

## 목적
에이전트의 토큰 사용량을 다양한 도구에서 추적하고, 비용을 산출하며, 급증 알림을 검증

## 사전 조건
- Azure OpenAI → Log Analytics Diagnostic Settings 활성화
- Grafana AI Foundry 대시보드 (ID: 24039) 임포트 완료

## 테스트 절차

### Step 1: 토큰 생성 부하
```bash
# 단일 에이전트를 반복 실행하여 토큰 부하 생성
for i in $(seq 1 20); do
  python agents/single-agent/agent.py
  sleep 5
done
```

### Step 2: Log Analytics에서 토큰 추적
```kql
// observability/log-analytics/queries/token-usage-by-agent.kql 실행
```

### Step 3: Grafana 대시보드 확인
1. Azure Managed Grafana → AI Foundry Dashboard
2. 패널 확인:
   - **Processed Inference Tokens** (TokenTransaction 메트릭)
   - **Prompt Tokens vs Completion Tokens**
   - **모델별 토큰 분포**

### Step 4: Azure Monitor 알림 검증
- 토큰 사용량이 임계값(100K/hour) 초과 시 알림 수신 확인
- Action Group 이메일 수신 확인

### Step 5: 비용 산출 쿼리
```kql
// 예상 비용 산출 (GPT-4o 기준 단가 적용)
AppTraces
| where TimeGenerated > ago(7d)
| where Properties has "gen_ai.usage"
| extend 
    promptTokens = toint(Properties["gen_ai.usage.prompt_tokens"]),
    completionTokens = toint(Properties["gen_ai.usage.completion_tokens"])
| summarize 
    TotalPromptTokens = sum(promptTokens),
    TotalCompletionTokens = sum(completionTokens)
| extend 
    PromptCost = TotalPromptTokens / 1000000.0 * 2.50,    // $2.50/1M input tokens
    CompletionCost = TotalCompletionTokens / 1000000.0 * 10.00,  // $10.00/1M output tokens
    TotalCost = PromptCost + CompletionCost
```

## 검증 포인트

| # | 항목 | 도구 | 기대 결과 |
|---|------|------|-----------|
| 1 | 토큰 집계 | Log Analytics (KQL) | 에이전트별·일별 토큰 합계 |
| 2 | 메트릭 차트 | Grafana | TokenTransaction 시계열 차트 |
| 3 | 알림 발생 | Azure Monitor | 임계값 초과 시 이메일 알림 |
| 4 | 비용 산출 | Log Analytics (KQL) | 예상 비용($) 산출 |
