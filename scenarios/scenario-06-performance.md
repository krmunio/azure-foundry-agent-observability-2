# 시나리오 06: 성능 기준선 수립

## 목적
에이전트 성능의 기준선(Baseline)을 수립하고,
레이턴시·처리량·토큰 효율성을 Grafana를 통해 종합 모니터링

## 테스트 절차

### Step 1: 기준선 데이터 수집
```bash
# 다양한 입력 크기로 에이전트 반복 실행
for size in short medium long; do
  for i in $(seq 1 10); do
    PROMPT_SIZE=$size python agents/single-agent/agent.py
    sleep 2
  done
done
```

### Step 2: Grafana 대시보드 기준선 확인
AI Foundry 대시보드 (ID: 24039)에서 확인:
- **AzureOpenAIRequests**: 시간당 요청 수
- **TokenTransaction**: 시간당 토큰 처리량
- **AzureOpenAITTLBInMS**: Time To Last Byte (레이턴시)

### Step 3: 백분위 레이턴시 분석
```kql
// observability/log-analytics/queries/aoai-latency-analysis.kql 실행
```

### Step 4: 성능 알림 규칙 설정
```
Azure Monitor → 알림 규칙:
- P95 Latency > 30초 → Sev 2
- Error Rate > 5% (5분 기준) → Sev 1
- 처리량 급감 (50% 이상 감소) → Sev 2
```

## Grafana 대시보드 구성

```
┌─────────────────────────────────────────────────────────────┐
│ Row 1: Overview KPIs                                        │
│ [Total Requests] [Avg Latency] [Error Rate] [Total Tokens]  │
├─────────────────────────────────────────────────────────────┤
│ Row 2: Latency Distribution                                 │
│ [P50/P95/P99 Time Series] [Latency Heatmap by Model]       │
├─────────────────────────────────────────────────────────────┤
│ Row 3: Throughput                                           │
│ [Requests/min] [Tokens/min] [By Deployment]                │
├─────────────────────────────────────────────────────────────┤
│ Row 4: Efficiency                                           │
│ [Prompt vs Completion Ratio] [Token/Request Avg] [Cost/Req] │
└─────────────────────────────────────────────────────────────┘
```

## 검증 포인트

| # | 항목 | 도구 | 기대 결과 |
|---|------|------|-----------|
| 1 | P50/P95/P99 수립 | Grafana + KQL | 백분위 레이턴시 기준선 값 확보 |
| 2 | 처리량 기준선 | Grafana | 안정 상태에서의 RPS 확인 |
| 3 | 토큰 효율성 | KQL | 입력 크기별 토큰 사용 비율 분석 |
| 4 | 모델별 비교 | Grafana | 배포별 성능 차이 시각화 |
