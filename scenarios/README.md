# 테스트 시나리오 개요

## 시나리오 목록

| # | 시나리오 | 관측 도구 | 검증 포인트 |
|---|---------|-----------|-------------|
| 01 | 기본 트레이싱 | App Insights, Foundry Portal | OTel 트레이스, Span 계층, E2E 트랜잭션 |
| 02 | 토큰·비용 추적 | LAW, Grafana, Azure Monitor | 토큰 사용량 집계, 비용 산출, 알림 |
| 03 | 에러 진단 | App Insights, LAW | 예외 추적, 에러율, Smart Detection |
| 04 | 보안 감사 | LAW, Azure Monitor | Key Vault 감사, API Key 접근, RBAC |
| 05 | 멀티에이전트 | App Insights, Foundry Portal | 분산 트레이싱, 상관 분석, 파이프라인 흐름 |
| 06 | 성능 기준선 | Grafana, App Insights | P50/P95/P99 레이턴시, 처리량, 병목 식별 |
| 07 | 지속 평가 | Foundry Portal, LAW | 품질 점수, Safety 평가, 드리프트 감지 |
