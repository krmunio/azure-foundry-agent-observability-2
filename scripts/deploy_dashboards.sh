#!/usr/bin/env bash
# deploy_dashboards.sh - Deploy Grafana dashboards and Azure Workbook
# Usage: ./scripts/deploy_dashboards.sh [--grafana-name <name>] [--resource-group <rg>]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Defaults
RESOURCE_GROUP="${RESOURCE_GROUP:-rg-foundry-agents-obs}"
SUBSCRIPTION="${SUBSCRIPTION:-07afa51f-f91c-499f-8744-1d6cfc340a77}"
GRAFANA_NAME="${GRAFANA_NAME:-}"
APP_INSIGHTS_NAME="${APP_INSIGHTS_NAME:-kateagentobs-law}"
LOCATION="${LOCATION:-eastus}"

# Parse arguments
while [[ $# -gt 0 ]]; do
  case $1 in
    --grafana-name) GRAFANA_NAME="$2"; shift 2 ;;
    --resource-group) RESOURCE_GROUP="$2"; shift 2 ;;
    --subscription) SUBSCRIPTION="$2"; shift 2 ;;
    --location) LOCATION="$2"; shift 2 ;;
    --help)
      echo "Usage: $0 [--grafana-name <name>] [--resource-group <rg>] [--subscription <id>] [--location <loc>]"
      exit 0
      ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

echo "============================================"
echo " Azure AI Foundry Agent Observability"
echo " Dashboard Deployment"
echo "============================================"
echo ""
echo "Resource Group : $RESOURCE_GROUP"
echo "Subscription   : $SUBSCRIPTION"
echo "Location       : $LOCATION"
echo ""

# Ensure Azure CLI is logged in
az account show > /dev/null 2>&1 || { echo "❌ Not logged in. Run 'az login' first."; exit 1; }
az account set --subscription "$SUBSCRIPTION"

# ──────────────────────────────────────────────
# 1. Auto-detect Grafana instance if not given
# ──────────────────────────────────────────────
if [[ -z "$GRAFANA_NAME" ]]; then
  echo "🔍 Auto-detecting Azure Managed Grafana instance..."
  GRAFANA_NAME=$(az grafana list \
    --resource-group "$RESOURCE_GROUP" \
    --query "[0].name" -o tsv 2>/dev/null || true)
  if [[ -z "$GRAFANA_NAME" ]]; then
    echo "⚠️  No Managed Grafana found in $RESOURCE_GROUP. Skipping Grafana deployment."
    echo "   Create one with: az grafana create -n <name> -g $RESOURCE_GROUP"
    SKIP_GRAFANA=true
  else
    echo "   Found: $GRAFANA_NAME"
    SKIP_GRAFANA=false
  fi
else
  SKIP_GRAFANA=false
fi

# ──────────────────────────────────────────────
# 2. Deploy custom Grafana dashboard
# ──────────────────────────────────────────────
DASHBOARD_FILE="$PROJECT_ROOT/observability/grafana/dashboard.json"

if [[ "$SKIP_GRAFANA" != "true" ]]; then
  echo ""
  echo "📊 Deploying custom Grafana dashboard..."
  if [[ ! -f "$DASHBOARD_FILE" ]]; then
    echo "❌ Dashboard file not found: $DASHBOARD_FILE"
    exit 1
  fi

  az grafana dashboard import \
    --name "$GRAFANA_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --definition "$DASHBOARD_FILE" \
    --overwrite true \
    2>&1 && echo "✅ Custom dashboard deployed successfully." \
         || echo "⚠️  Custom dashboard deployment failed. Check Grafana permissions."

  # ──────────────────────────────────────────────
  # 3. Import pre-built AI Foundry dashboard (ID: 24039)
  # ──────────────────────────────────────────────
  echo ""
  echo "📊 Importing pre-built AI Foundry Grafana dashboard (ID: 24039)..."
  az grafana dashboard import \
    --name "$GRAFANA_NAME" \
    --resource-group "$RESOURCE_GROUP" \
    --definition 24039 \
    --overwrite true \
    2>&1 && echo "✅ AI Foundry dashboard (24039) imported successfully." \
         || echo "⚠️  AI Foundry dashboard import failed. Dashboard may not be available on grafana.com."
else
  echo ""
  echo "⏭️  Skipping Grafana deployment (no instance found)."
fi

# ──────────────────────────────────────────────
# 4. Deploy Azure Workbook
# ──────────────────────────────────────────────
WORKBOOK_FILE="$PROJECT_ROOT/observability/workbooks/agent-overview.json"
WORKBOOK_NAME="agent-observability-overview"
WORKBOOK_DISPLAY_NAME="Azure AI Foundry Agent Observability"

echo ""
echo "📓 Deploying Azure Workbook..."

if [[ ! -f "$WORKBOOK_FILE" ]]; then
  echo "❌ Workbook file not found: $WORKBOOK_FILE"
  exit 1
fi

APP_INSIGHTS_ID=$(az monitor app-insights component show \
  --app "$APP_INSIGHTS_NAME" \
  --resource-group "$RESOURCE_GROUP" \
  --query "id" -o tsv 2>/dev/null || true)

if [[ -z "$APP_INSIGHTS_ID" ]]; then
  echo "⚠️  App Insights '$APP_INSIGHTS_NAME' not found. Trying to find any App Insights in the resource group..."
  APP_INSIGHTS_ID=$(az monitor app-insights component list \
    --resource-group "$RESOURCE_GROUP" \
    --query "[0].id" -o tsv 2>/dev/null || true)
fi

if [[ -z "$APP_INSIGHTS_ID" ]]; then
  echo "❌ No Application Insights found in $RESOURCE_GROUP. Cannot deploy workbook."
  exit 1
fi

echo "   App Insights: $APP_INSIGHTS_ID"

# Generate a deterministic GUID for the workbook based on the name
WORKBOOK_ID=$(python3 -c "import uuid; print(uuid.uuid5(uuid.NAMESPACE_DNS, '$WORKBOOK_NAME'))" 2>/dev/null \
  || echo "$(uuidgen 2>/dev/null || cat /proc/sys/kernel/random/uuid)")

# Deploy workbook using ARM template wrapper
WORKBOOK_CONTENT=$(cat "$WORKBOOK_FILE" | python3 -c "import sys,json; print(json.dumps(json.dumps(json.load(sys.stdin))))")

ARM_TEMPLATE=$(cat <<ARMEOF
{
  "\$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#",
  "contentVersion": "1.0.0.0",
  "resources": [
    {
      "type": "Microsoft.Insights/workbooks",
      "apiVersion": "2022-04-01",
      "name": "$WORKBOOK_ID",
      "location": "$LOCATION",
      "kind": "shared",
      "properties": {
        "displayName": "$WORKBOOK_DISPLAY_NAME",
        "serializedData": $WORKBOOK_CONTENT,
        "version": "1.0",
        "sourceId": "$APP_INSIGHTS_ID",
        "category": "workbook"
      }
    }
  ]
}
ARMEOF
)

ARM_FILE="$SCRIPT_DIR/.workbook-arm-template.json"
echo "$ARM_TEMPLATE" > "$ARM_FILE"

az deployment group create \
  --resource-group "$RESOURCE_GROUP" \
  --template-file "$ARM_FILE" \
  --name "deploy-agent-workbook-$(date +%Y%m%d%H%M%S)" \
  2>&1 && echo "✅ Azure Workbook deployed successfully." \
       || echo "⚠️  Workbook deployment failed. Check permissions and App Insights resource."

# Cleanup temp ARM template
rm -f "$ARM_FILE"

echo ""
echo "============================================"
echo " Deployment Complete!"
echo "============================================"
echo ""
if [[ "$SKIP_GRAFANA" != "true" ]]; then
  echo "Grafana: https://$GRAFANA_NAME.grafana.azure.com"
fi
echo "Workbook: Open Azure Portal → Monitor → Workbooks → '$WORKBOOK_DISPLAY_NAME'"
echo ""
