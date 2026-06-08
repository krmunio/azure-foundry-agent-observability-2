# 시나리오 07: 지속 평가 (Continuous Evaluation)

## 목적
Foundry의 Continuous Evaluation 기능을 통해 에이전트 품질·안전성을 지속 모니터링하고,
드리프트 감지 및 품질 저하 알림 체계를 구축

## ⚠️ 제약사항
> Continuous Evaluation 설정 및 결과 확인은 **Foundry Portal 또는 Foundry SDK**에서만 가능합니다.
> Grafana/Workbook으로 평가 점수를 직접 내보내기하는 기능은 현재 제공되지 않습니다.

## 테스트 절차

### Step 1: Foundry Portal에서 Evaluator 설정
1. Foundry Portal → Project → Evaluations
2. 다음 Evaluator 활성화:
   - **Groundedness**: 응답이 근거 데이터에 기반하는지
   - **Relevance**: 질문과 응답의 관련성
   - **Coherence**: 응답의 논리적 일관성
   - **Fluency**: 응답의 유창성
   - **Safety**: 유해/부적절 콘텐츠 여부

### Step 2: 에이전트 반복 실행
```bash
# 다양한 시나리오로 에이전트 실행
python agents/single-agent/agent.py
python agents/multi-agent/orchestrator.py
```

### Step 3: 평가 결과 확인
1. Foundry Portal → Evaluations → Results
2. 각 Evaluator 점수 추이 확인
3. 품질 점수가 임계값 이하인 실행 식별

### Step 4: 프로그래밍 방식 평가 (SDK)
```python
from azure.ai.projects import AIProjectClient
from azure.identity import DefaultAzureCredential

client = AIProjectClient(
    credential=DefaultAzureCredential(),
    project_id="<project-id>"
)

# 평가 결과 조회
evaluations = client.evaluations.list()
for eval in evaluations:
    print(f"Run: {eval.run_id}, Score: {eval.metrics}")
```

### Step 5: 간접 모니터링 (Log Analytics)
> 평가 점수 자체는 LAW로 직접 전송되지 않으나,
> 에이전트 실행 메트릭(토큰, 레이턴시, 에러율)의 변화를 통해 간접적 품질 저하를 감지

```kql
// 에이전트 응답 품질 간접 지표: 평균 응답 길이 추이 (드리프트 감지)
AppTraces
| where Properties has "gen_ai.usage.completion_tokens"
| extend completionTokens = toint(Properties["gen_ai.usage.completion_tokens"])
| summarize 
    AvgCompletionTokens = avg(completionTokens),
    StdDev = stdev(completionTokens)
  by bin(TimeGenerated, 1d)
| extend UpperBound = AvgCompletionTokens + 2 * StdDev,
         LowerBound = AvgCompletionTokens - 2 * StdDev
| render timechart
```

## 검증 포인트

| # | 항목 | 도구 | 기대 결과 |
|---|------|------|-----------|
| 1 | Evaluator 점수 | Foundry Portal | 각 평가 항목의 점수 확인 |
| 2 | 시계열 추이 | Foundry Portal | 평가 점수의 시간별 추이 |
| 3 | 임계값 알림 | Foundry Portal | 품질 저하 시 알림 수신 |
| 4 | 간접 드리프트 | Log Analytics | 응답 토큰 수 변동 이상 감지 |
| 5 | SDK 연동 | Python SDK | 프로그래밍 방식 평가 결과 조회 |
