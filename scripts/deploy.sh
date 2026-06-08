#!/bin/bash
# Azure Foundry Agent Observability - 전체 배포 스크립트
# 인프라 (Bicep) + 컨테이너 이미지 빌드/푸시 + Container Apps 배포

set -euo pipefail

RESOURCE_GROUP="${1:?Usage: $0 <resource-group-name> [location] [prefix]}"
LOCATION="${2:-eastus2}"
PREFIX="${3:-kateagentobs}"
ACR_NAME="${PREFIX}acr"

echo "=== Azure Foundry Agent Observability 전체 배포 ==="
echo "Resource Group : $RESOURCE_GROUP"
echo "Location       : $LOCATION"
echo "Prefix         : $PREFIX"
echo "ACR            : $ACR_NAME"
echo ""

# ── 1. 리소스 그룹 ──
echo "[1/4] 리소스 그룹 생성..."
az group create --name "$RESOURCE_GROUP" --location "$LOCATION" --output none

# ── 2. 인프라 배포 (Bicep - ACR 포함) ──
echo "[2/4] 인프라 배포 (Bicep)..."
DEPLOY_OUTPUT=$(az deployment group create \
  --resource-group "$RESOURCE_GROUP" \
  --template-file infra/main.bicep \
  --parameters infra/parameters.json \
  --parameters prefix="$PREFIX" location="$LOCATION" \
  --output json)

APP_INSIGHTS_CS=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.appInsightsConnectionString.value')
AOAI_ENDPOINT=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.openAIEndpoint.value')
AI_PROJECT_ID=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.aiProjectId.value')
COSMOS_ENDPOINT=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.cosmosEndpoint.value')
GRAFANA_ENDPOINT=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.grafanaEndpoint.value')
ACR_LOGIN_SERVER=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.acrLoginServer.value')

# ── 3. 컨테이너 이미지 빌드 & 푸시 (ACR 원격 빌드 - Docker 불필요) ──
echo "[3/4] 컨테이너 이미지 빌드 & 푸시 (ACR Remote Build)..."
ACR_NAME=$(echo "$ACR_LOGIN_SERVER" | cut -d'.' -f1)

az acr build \
  --registry "$ACR_NAME" \
  --image single-agent:latest \
  --target single-agent \
  --file Dockerfile \
  . --no-logs

az acr build \
  --registry "$ACR_NAME" \
  --image multi-agent:latest \
  --target multi-agent \
  --file Dockerfile \
  . --no-logs

# ── 4. Container Apps 이미지 업데이트 ──
echo "[4/4] Container Apps 배포..."
az containerapp update \
  --name "${PREFIX}-single-agent" \
  --resource-group "$RESOURCE_GROUP" \
  --image "${ACR_LOGIN_SERVER}/single-agent:latest" \
  --output none

az containerapp update \
  --name "${PREFIX}-multi-agent" \
  --resource-group "$RESOURCE_GROUP" \
  --image "${ACR_LOGIN_SERVER}/multi-agent:latest" \
  --output none

# ── .env 생성 ──
cat > .env <<EOF
APPLICATIONINSIGHTS_CONNECTION_STRING=$APP_INSIGHTS_CS
AZURE_OPENAI_ENDPOINT=$AOAI_ENDPOINT
AZURE_OPENAI_DEPLOYMENT=gpt-51
AZURE_AI_PROJECT_ENDPOINT=${AOAI_ENDPOINT}api/projects/kateagentobs-project
COSMOS_ENDPOINT=$COSMOS_ENDPOINT
ENVIRONMENT=dev
OTEL_AGENT_FRAMEWORK_SENSITIVE_DATA_ENABLED=false
EOF

echo ""
echo "=== 배포 완료 ==="
echo "App Insights  : ${APP_INSIGHTS_CS:0:50}..."
echo "OpenAI        : $AOAI_ENDPOINT"
echo "AI Project    : $AI_PROJECT_ID"
echo "Cosmos DB     : $COSMOS_ENDPOINT"
echo "Grafana       : $GRAFANA_ENDPOINT"
echo "Single Agent  : https://$(az containerapp show --name ${PREFIX}-single-agent -g $RESOURCE_GROUP --query properties.configuration.ingress.fqdn -o tsv 2>/dev/null || echo 'pending')"
echo "Multi Agent   : https://$(az containerapp show --name ${PREFIX}-multi-agent -g $RESOURCE_GROUP --query properties.configuration.ingress.fqdn -o tsv 2>/dev/null || echo 'pending')"
echo ""
echo ".env 파일이 생성되었습니다."
echo ""
echo "다음 단계:"
echo "  1. Grafana 포털에서 AI Foundry 대시보드 (ID: 24039) 임포트"
echo "  2. Foundry Portal에서 에이전트 프로젝트 확인"
echo "  3. az containerapp logs show --name ${PREFIX}-single-agent -g $RESOURCE_GROUP"
