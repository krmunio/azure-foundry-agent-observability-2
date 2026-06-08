# 제약사항 및 도구별 한계

## ⚠️ Foundry Portal 제약사항

| 항목 | 설명 |
|------|------|
| **에이전트 평가 결과** | Foundry Portal에서만 확인 가능. Grafana/Workbook으로 내보내기 불가 (API 미제공) |
| **Content Filtering 상세** | Foundry Portal 내에서만 drill-down 가능 |
| **에이전트 배포 관리** | Foundry Portal 또는 SDK를 통해서만 가능 |
| **Continuous Evaluation 설정** | Foundry Portal 또는 Foundry SDK에서만 구성 가능 |
| **Reasoning Steps 시각화** | 에이전트의 추론 단계별 뷰는 Foundry Portal E2E Transaction 뷰에서만 제공 |

## ⚠️ Grafana 제약사항

| 항목 | 설명 |
|------|------|
| **Azure Managed Grafana 필요** | OSS Grafana가 아닌 Azure Managed Grafana 사용 필요 (Azure Monitor 데이터소스 플러그인) |
| **Grafana ↔ LAW 쿼리 제한** | KQL 쿼리 결과 행 수 제한 존재 (기본 10,000행) |
| **실시간성** | 최소 갱신 주기 1분 (Live Metrics는 App Insights에서만 가능) |
| **프리빌트 대시보드 커스터마이징** | ID 24039 대시보드는 Import 후 수정 가능하나, 업데이트 시 덮어쓰기 주의 |

## ⚠️ Application Insights 제약사항

| 항목 | 설명 |
|------|------|
| **민감 데이터** | 프롬프트/응답 데이터 기록 시 `OTEL_AGENT_FRAMEWORK_SENSITIVE_DATA_ENABLED=true` 필요. 프로덕션에서는 PII 노출 위험 |
| **데이터 보관** | 기본 90일. 장기 보관 시 LAW Export Rule 또는 Continuous Export 설정 필요 |
| **샘플링** | 고트래픽 시 자동 샘플링 발생 → 일부 트레이스 누락 가능. `fixed_rate_sampling` 조정 필요 |
| **일일 데이터 캡** | 기본 일일 데이터 캡 존재. 초과 시 수집 중단 → 프로덕션 환경에서는 반드시 해제 또는 상향 |

## ⚠️ Log Analytics Workspace 제약사항

| 항목 | 설명 |
|------|------|
| **수집 지연** | 데이터 수집 후 쿼리 가능까지 최대 5분 지연 (near real-time, not real-time) |
| **쿼리 타임아웃** | 기본 쿼리 타임아웃 10분. 대용량 데이터 쿼리 시 최적화 필요 |
| **비용** | 수집 데이터 양에 따라 비용 증가. Commitment Tier 또는 Basic Logs 활용으로 최적화 |
| **Cross-workspace 쿼리** | 가능하나 성능 저하. 단일 LAW로 통합 권장 |

## ⚠️ Azure Monitor 제약사항

| 항목 | 설명 |
|------|------|
| **커스텀 메트릭** | 에이전트 비즈니스 메트릭은 OTel SDK를 통해 수동 계측 필요 |
| **알림 평가 주기** | Metric Alert 최소 1분, Log Alert 최소 5분 |
| **Action Group** | 무료 알림 한도 존재 (이메일 1,000/월, SMS 100/월 등) |

## 📌 도구 선택 가이드

```
질문: "이 데이터를 어디서 봐야 하나요?"

에이전트 추론 과정이 궁금하다     → Foundry Portal
에이전트 E2E 트레이스가 필요하다  → Application Insights (Transaction Search)
인프라 + 에이전트 통합 뷰가 필요  → Grafana
보안 감사 리포트가 필요하다       → Workbook + Log Analytics
실시간 알림이 필요하다            → Azure Monitor Alerts
장기 로그 분석이 필요하다         → Log Analytics (KQL)
비용 최적화 분석이 필요하다       → Grafana + Log Analytics
에이전트 품질 평가가 필요하다     → Foundry Portal (Continuous Evaluation)
```
