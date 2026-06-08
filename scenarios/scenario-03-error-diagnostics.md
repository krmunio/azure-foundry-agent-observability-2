# 시나리오 03: 에러 진단 및 장애 분석

## 목적
에이전트 실행 중 발생하는 에러를 Application Insights에서 추적하고, 근본 원인 분석(RCA) 수행

## 테스트 절차

### Step 1: 의도적 에러 유발
에이전트에 다음과 같은 에러 시나리오를 트리거:
- **Rate Limit (429)**: 빠른 연속 호출
- **Invalid Model**: 존재하지 않는 모델 이름 사용
- **Context Length Exceeded**: 매우 긴 입력 전송
- **Tool Execution Failure**: 잘못된 도구 호출

### Step 2: App Insights Failures 탭 확인
1. Azure Portal → Application Insights → **Failures**
2. 에러 유형별 분류 확인
3. 개별 에러의 E2E Transaction 추적

### Step 3: Smart Detection 확인
1. Application Insights → **Smart Detection**
2. 이상 패턴 자동 감지 여부 확인 (에러율 급증 등)

### Step 4: KQL 분석
```kql
// observability/app-insights/queries/agent-error-analysis.kql 실행
```

## 검증 포인트

| # | 항목 | 도구 | 기대 결과 |
|---|------|------|-----------|
| 1 | 에러 분류 | App Insights Failures | HTTP 상태 코드별 에러 분류 |
| 2 | 스택 트레이스 | App Insights Transaction Details | 에러의 전체 호출 스택 확인 |
| 3 | 에러율 추이 | App Insights / Grafana | 시간대별 에러율 시계열 |
| 4 | Smart Detection | App Insights | 이상 패턴 자동 감지 알림 |
| 5 | 상관 분석 | Log Analytics | 에이전트 에러 ↔ Azure OpenAI 로그 상관 |

## 에러 유형별 확인 쿼리
```kql
// Rate Limit 에러 추적
AppDependencies
| where ResultCode == "429"
| summarize Count=count(), AvgRetryAfter=avg(toint(Properties["retry-after"]))
  by bin(TimeGenerated, 5m)
| render timechart
```
