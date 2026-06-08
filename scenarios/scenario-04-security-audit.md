# 시나리오 04: 보안 감사

## 목적
에이전트 환경의 보안 이벤트를 Log Analytics와 Azure Monitor를 통해 감시하고,
보안 위협을 사전 감지하는 알림 체계를 검증

## 보안 관측 영역

### 4.1 Key Vault 접근 감사
```kql
// observability/log-analytics/queries/keyvault-security-audit.kql 실행
```

**검증 항목**:
- 비정상 시간대 접근 감지
- 실패한 접근 시도 (403/401) 추적
- 다수 IP에서의 접근 감지

### 4.2 Azure OpenAI API Key 관리
```kql
// Activity Log: API Key 목록 조회 감지
AzureActivity
| where OperationNameValue == "Microsoft.CognitiveServices/accounts/listKeys/action"
| project TimeGenerated, Caller, CallerIpAddress, ActivityStatusValue
| order by TimeGenerated desc
```

**알림 규칙**: `infra/main.bicep`의 `keyAccessAlert` 리소스 참조

### 4.3 RBAC 변경 감지
```kql
AzureActivity
| where OperationNameValue has_any (
    "Microsoft.Authorization/roleAssignments/write",
    "Microsoft.Authorization/roleAssignments/delete"
)
| extend 
    changedBy = Caller,
    roleDefinitionId = tostring(Properties_d["requestbody"])
| project TimeGenerated, changedBy, CallerIpAddress, OperationNameValue
```

### 4.4 프롬프트 인젝션 감시
```kql
// 의심스러운 프롬프트 패턴 감지
AppTraces
| where Properties has "input.message"
| extend inputMsg = tostring(Properties["input.message"])
| where inputMsg has_any (
    "ignore previous instructions",
    "system prompt",
    "you are now",
    "disregard",
    "override"
)
| project TimeGenerated, inputMsg, Properties
```

### 4.5 Content Safety 위반
> ⚠️ **제약사항**: Content Filtering 상세 결과는 **Foundry Portal에서만** 확인 가능

```
Foundry Portal → Project → Safety → Content Filtering Results
```

## 검증 포인트

| # | 항목 | 도구 | 기대 결과 |
|---|------|------|-----------|
| 1 | KV 비정상 접근 | Log Analytics | 실패 접근 5회 이상 또는 다중 IP 감지 |
| 2 | API Key 접근 알림 | Azure Monitor | Activity Log Alert 발생 |
| 3 | RBAC 변경 추적 | Log Analytics | 역할 할당/삭제 이력 기록 |
| 4 | 프롬프트 인젝션 | App Insights + KQL | 의심 패턴 탐지 |
| 5 | Content Safety | Foundry Portal | 유해 콘텐츠 필터링 결과 확인 |

## 보안 Workbook
> `observability/workbooks/` 에 보안 감사 전용 Workbook 템플릿 제공
