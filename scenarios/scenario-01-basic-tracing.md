# 시나리오 01: 기본 트레이싱

## 목적
MAF 에이전트의 OpenTelemetry 트레이스가 Application Insights로 정상 수집되는지 검증

## 사전 조건
- Azure AI Foundry 프로젝트에 Application Insights 연결 완료
- `APPLICATIONINSIGHTS_CONNECTION_STRING` 환경 변수 설정
- `agents/single-agent/agent.py` 실행 가능 상태

## 테스트 절차

### Step 1: 에이전트 실행
```bash
cd agents/single-agent
python agent.py
```

### Step 2: Application Insights 확인
1. Azure Portal → Application Insights → **Transaction Search**
2. "single-agent-demo" 서비스의 트레이스 확인
3. 트레이스 계층 구조 검증:
   ```
   agent-session (Root Span)
   ├── agent-turn #1
   │   ├── Azure.AI.Projects.createMessage
   │   └── Azure.AI.Projects.createAndProcessRun
   │       └── Azure.OpenAI.chat.completions
   ├── agent-turn #2
   │   └── ...
   └── agent-turn #3 (에러 포함)
   ```

### Step 3: Foundry Portal 확인
1. Foundry Portal → Agent Monitoring Dashboard
2. 에이전트 실행 목록에서 해당 세션 drill-down
3. 각 턴별 reasoning steps 확인

## 검증 포인트

| # | 항목 | 확인 방법 | 기대 결과 |
|---|------|-----------|-----------|
| 1 | Span 생성 | App Insights Transaction Search | Root + Child Spans 계층 확인 |
| 2 | 속성 태깅 | Span Custom Properties | agent.id, agent.type, run.status 존재 |
| 3 | 에러 기록 | Exceptions 테이블 | Turn #3에 에러 기록 |
| 4 | 토큰 메트릭 | Span Attributes | gen_ai.usage.* 속성 존재 |
| 5 | Foundry 뷰 | Foundry Portal | 에이전트 세션 및 단계별 뷰 |

## 관련 KQL
```kql
// 트레이스 확인
AppDependencies
| where AppRoleName == "single-agent-demo"
| where TimeGenerated > ago(1h)
| project TimeGenerated, Name, DurationMs, Success, Properties
| order by TimeGenerated desc
```
