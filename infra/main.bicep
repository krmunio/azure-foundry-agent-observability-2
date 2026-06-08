// Azure Foundry Agent Observability - Infrastructure as Code
// 에이전트 옵저버빌리티에 필요한 모든 Azure 리소스를 프로비저닝합니다.
// AI Foundry Hub/Project, Managed Grafana, Container Apps, Cosmos DB 포함

@description('리소스 접두사')
param prefix string = 'agentobs'

@description('위치')
param location string = resourceGroup().location

@description('Azure OpenAI 모델 배포 이름')
param openAIDeploymentName string = 'gpt-51'

@description('Log Analytics 보관 기간 (일)')
param logRetentionDays int = 90

@description('ACR 이름 (전역 고유)')
param acrName string = '${prefix}acr'

@description('Container Apps 이미지 (초기 배포용)')
param containerImage string = 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'

@description('알림 수신 이메일')
param alertEmail string = 'admin@example.com'

@description('VNet CIDR')
param vnetAddressPrefix string = '10.0.0.0/16'

// ============================================================
// 0. Network Layer (VNet + Private DNS Zones)
// ============================================================

module network 'network.bicep' = {
  name: 'network-deployment'
  params: {
    prefix: prefix
    location: location
    vnetAddressPrefix: vnetAddressPrefix
  }
}

// ============================================================
// 1. Observability Layer
// ============================================================

// --- Azure Container Registry ---
resource acr 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: acrName
  location: location
  sku: { name: 'Premium' }
  properties: {
    adminUserEnabled: true
    publicNetworkAccess: 'Disabled'
    networkRuleBypassOptions: 'AzureServices'
  }
}

// --- Log Analytics Workspace ---
resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: '${prefix}-law'
  location: location
  properties: {
    sku: { name: 'PerGB2018' }
    retentionInDays: logRetentionDays
    features: {
      enableLogAccessUsingOnlyResourcePermissions: true
    }
  }
}

// --- Application Insights ---
resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: '${prefix}-ai'
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: logAnalytics.id
    IngestionMode: 'LogAnalytics'
    DisableIpMasking: false
  }
}

// --- Azure Managed Grafana ---
resource grafana 'Microsoft.Dashboard/grafana@2023-09-01' = {
  name: '${prefix}-grafana'
  location: location
  sku: { name: 'Standard' }
  identity: { type: 'SystemAssigned' }
  properties: {
    zoneRedundancy: 'Disabled'
    apiKey: 'Enabled'
    deterministicOutboundIP: 'Disabled'
    grafanaIntegrations: {
      azureMonitorWorkspaceIntegrations: []
    }
  }
}

// Grafana에 Monitoring Reader 역할 부여 (LAW + Azure Monitor 데이터 읽기)
resource grafanaMonitoringRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, grafana.id, 'monitoring-reader')
  properties: {
    principalId: grafana.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '43d0d8ad-25c7-4714-9337-8ba259a9fe05') // Monitoring Reader
  }
}

// ============================================================
// 2. AI / Agent Layer
// ============================================================

// --- Azure OpenAI Service ---
resource openAI 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: '${prefix}-aoai'
  location: location
  kind: 'OpenAI'
  sku: { name: 'S0' }
  identity: { type: 'SystemAssigned' }
  properties: {
    customSubDomainName: '${prefix}-aoai'
    publicNetworkAccess: 'Disabled'
    disableLocalAuth: false
    networkAcls: {
      defaultAction: 'Deny'
    }
  }
}

resource openAIDeployment 'Microsoft.CognitiveServices/accounts/deployments@2024-10-01' = {
  parent: openAI
  name: openAIDeploymentName
  sku: {
    name: 'Standard'
    capacity: 30
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: 'gpt-5.1'
      version: '2025-11-13'
    }
  }
}

// --- Azure AI Foundry Hub ---
resource aiHub 'Microsoft.MachineLearningServices/workspaces@2024-10-01' = {
  name: '${prefix}-hub'
  location: location
  kind: 'Hub'
  sku: { name: 'Basic', tier: 'Basic' }
  identity: { type: 'SystemAssigned' }
  properties: {
    friendlyName: '${prefix} AI Foundry Hub'
    storageAccount: storageAccount.id
    keyVault: keyVault.id
    applicationInsights: appInsights.id
    publicNetworkAccess: 'Disabled'
    managedNetwork: {
      isolationMode: 'AllowInternetOutbound'
    }
  }
}

// --- Azure AI Foundry Project ---
resource aiProject 'Microsoft.MachineLearningServices/workspaces@2024-10-01' = {
  name: '${prefix}-project'
  location: location
  kind: 'Project'
  sku: { name: 'Basic', tier: 'Basic' }
  identity: { type: 'SystemAssigned' }
  properties: {
    friendlyName: 'Agent Observability Project'
    hubResourceId: aiHub.id
    publicNetworkAccess: 'Disabled'
  }
}

// AI Foundry Hub ↔ OpenAI 연결
resource aiHubOpenAIConnection 'Microsoft.MachineLearningServices/workspaces/connections@2024-10-01' = {
  parent: aiHub
  name: 'aoai-connection'
  properties: {
    category: 'AzureOpenAI'
    authType: 'AAD'
    target: openAI.properties.endpoint
    metadata: {
      ApiType: 'Azure'
      ResourceId: openAI.id
    }
  }
}

// ============================================================
// 3. Data Layer
// ============================================================

// --- Key Vault ---
resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: '${prefix}-kv'
  location: location
  properties: {
    sku: { family: 'A', name: 'standard' }
    tenantId: subscription().tenantId
    enableRbacAuthorization: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 90
    publicNetworkAccess: 'disabled'
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'AzureServices'
    }
  }
}

// --- Storage Account ---
resource storageAccount 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: '${prefix}storage'
  location: location
  sku: { name: 'Standard_LRS' }
  kind: 'StorageV2'
  properties: {
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    publicNetworkAccess: 'Disabled'
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'AzureServices'
    }
  }
}

// --- Cosmos DB (멀티에이전트 상태 관리) ---
resource cosmosDb 'Microsoft.DocumentDB/databaseAccounts@2024-05-15' = {
  name: '${prefix}-cosmos'
  location: location
  kind: 'GlobalDocumentDB'
  properties: {
    databaseAccountOfferType: 'Standard'
    locations: [
      { locationName: location, failoverPriority: 0, isZoneRedundant: false }
    ]
    consistencyPolicy: { defaultConsistencyLevel: 'Session' }
    capabilities: [
      { name: 'EnableServerless' }
    ]
    disableLocalAuth: false
    publicNetworkAccess: 'Disabled'
  }
}

resource cosmosDatabase 'Microsoft.DocumentDB/databaseAccounts/sqlDatabases@2024-05-15' = {
  parent: cosmosDb
  name: 'agent-state'
  properties: {
    resource: { id: 'agent-state' }
  }
}

resource cosmosContainer 'Microsoft.DocumentDB/databaseAccounts/sqlDatabases/containers@2024-05-15' = {
  parent: cosmosDatabase
  name: 'sessions'
  properties: {
    resource: {
      id: 'sessions'
      partitionKey: { paths: ['/agentId'], kind: 'Hash' }
      defaultTtl: 86400 // 24시간
    }
  }
}

// ============================================================
// 4. App Hosting (Container Apps)
// ============================================================

// --- Container Apps Environment ---
resource containerAppEnv 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: '${prefix}-cae'
  location: location
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalytics.properties.customerId
        sharedKey: logAnalytics.listKeys().primarySharedKey
      }
    }
    daprAIConnectionString: appInsights.properties.ConnectionString
    vnetConfiguration: {
      infrastructureSubnetId: network.outputs.containerAppsSubnetId
      internal: true
    }
  }
}

// --- Container App: Single Agent ---
resource singleAgentApp 'Microsoft.App/containerApps@2024-03-01' = {
  name: '${prefix}-single-agent'
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    managedEnvironmentId: containerAppEnv.id
    configuration: {
      ingress: {
        external: false
        targetPort: 8080
      }
      registries: [
        {
          server: acr.properties.loginServer
          username: acr.listCredentials().username
          passwordSecretRef: 'acr-password'
        }
      ]
      secrets: [
        { name: 'appinsights-cs', value: appInsights.properties.ConnectionString }
        { name: 'acr-password', value: acr.listCredentials().passwords[0].value }
      ]
    }
    template: {
      containers: [
        {
          name: 'single-agent'
          image: containerImage
          resources: { cpu: json('0.5'), memory: '1Gi' }
          env: [
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', secretRef: 'appinsights-cs' }
            { name: 'AZURE_OPENAI_ENDPOINT', value: openAI.properties.endpoint }
            { name: 'AZURE_OPENAI_DEPLOYMENT', value: openAIDeploymentName }
            { name: 'AZURE_AI_PROJECT_ENDPOINT', value: '${openAI.properties.endpoint}api/projects/${aiProject.name}' }
            { name: 'COSMOS_ENDPOINT', value: cosmosDb.properties.documentEndpoint }
            { name: 'ENVIRONMENT', value: 'dev' }
            { name: 'OTEL_AGENT_FRAMEWORK_SENSITIVE_DATA_ENABLED', value: 'false' }
          ]
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 3
      }
    }
  }
}

// --- Container App: Multi Agent ---
resource multiAgentApp 'Microsoft.App/containerApps@2024-03-01' = {
  name: '${prefix}-multi-agent'
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    managedEnvironmentId: containerAppEnv.id
    configuration: {
      ingress: {
        external: false
        targetPort: 8080
      }
      registries: [
        {
          server: acr.properties.loginServer
          username: acr.listCredentials().username
          passwordSecretRef: 'acr-password'
        }
      ]
      secrets: [
        { name: 'appinsights-cs', value: appInsights.properties.ConnectionString }
        { name: 'acr-password', value: acr.listCredentials().passwords[0].value }
      ]
    }
    template: {
      containers: [
        {
          name: 'multi-agent'
          image: containerImage
          resources: { cpu: json('1.0'), memory: '2Gi' }
          env: [
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', secretRef: 'appinsights-cs' }
            { name: 'AZURE_OPENAI_ENDPOINT', value: openAI.properties.endpoint }
            { name: 'AZURE_OPENAI_DEPLOYMENT', value: openAIDeploymentName }
            { name: 'AZURE_AI_PROJECT_ENDPOINT', value: '${openAI.properties.endpoint}api/projects/${aiProject.name}' }
            { name: 'COSMOS_ENDPOINT', value: cosmosDb.properties.documentEndpoint }
            { name: 'ENVIRONMENT', value: 'dev' }
          ]
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 5
      }
    }
  }
}

// Container Apps → OpenAI RBAC (Cognitive Services OpenAI User)
resource singleAgentOpenAIRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, singleAgentApp.id, 'openai-user')
  scope: openAI
  properties: {
    principalId: singleAgentApp.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd') // Cognitive Services OpenAI User
  }
}

resource multiAgentOpenAIRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, multiAgentApp.id, 'openai-user')
  scope: openAI
  properties: {
    principalId: multiAgentApp.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd')
  }
}

// ============================================================
// 5. Diagnostic Settings
// ============================================================

resource openAIDiag 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'aoai-to-law'
  scope: openAI
  properties: {
    workspaceId: logAnalytics.id
    logs: [
      { categoryGroup: 'allLogs', enabled: true }
    ]
    metrics: [
      { category: 'AllMetrics', enabled: true }
    ]
  }
}

resource kvDiag 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'kv-to-law'
  scope: keyVault
  properties: {
    workspaceId: logAnalytics.id
    logs: [
      { categoryGroup: 'audit', enabled: true }
    ]
    metrics: [
      { category: 'AllMetrics', enabled: true }
    ]
  }
}

resource cosmosDiag 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'cosmos-to-law'
  scope: cosmosDb
  properties: {
    workspaceId: logAnalytics.id
    logs: [
      { categoryGroup: 'allLogs', enabled: true }
    ]
    metrics: [
      { category: 'AllMetrics', enabled: true }
    ]
  }
}

resource storageDiag 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'storage-to-law'
  scope: storageAccount
  properties: {
    workspaceId: logAnalytics.id
    metrics: [
      { category: 'AllMetrics', enabled: true }
    ]
  }
}

// ============================================================
// 6. Alerting
// ============================================================

resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: '${prefix}-alerts-ag'
  location: 'global'
  properties: {
    groupShortName: 'AgentAlerts'
    enabled: true
    emailReceivers: [
      {
        name: 'admin'
        emailAddress: alertEmail
        useCommonAlertSchema: true
      }
    ]
  }
}

// Metric Alert: 토큰 사용량 급증
resource tokenAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: '${prefix}-token-spike'
  location: 'global'
  properties: {
    description: 'Azure OpenAI 토큰 사용량 급증 감지'
    severity: 2
    enabled: true
    scopes: [openAI.id]
    evaluationFrequency: 'PT5M'
    windowSize: 'PT1H'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'TokenSpike'
          metricName: 'TokenTransaction'
          operator: 'GreaterThan'
          threshold: 100000
          timeAggregation: 'Total'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [{ actionGroupId: actionGroup.id }]
  }
}

// Metric Alert: API 에러율 증가
resource errorRateAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: '${prefix}-error-rate'
  location: 'global'
  properties: {
    description: 'Azure OpenAI API 에러율 증가 감지'
    severity: 1
    enabled: true
    scopes: [openAI.id]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'HighErrorRate'
          metricName: 'ClientErrors'
          operator: 'GreaterThan'
          threshold: 10
          timeAggregation: 'Total'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [{ actionGroupId: actionGroup.id }]
  }
}

// Activity Log Alert: API Key 접근 감지
resource keyAccessAlert 'Microsoft.Insights/activityLogAlerts@2020-10-01' = {
  name: '${prefix}-key-access'
  location: 'global'
  properties: {
    description: 'Cognitive Services API Key 목록 조회 감지'
    enabled: true
    scopes: [resourceGroup().id]
    condition: {
      allOf: [
        { field: 'category', equals: 'Administrative' }
        { field: 'operationName', equals: 'Microsoft.CognitiveServices/accounts/listKeys/action' }
      ]
    }
    actions: {
      actionGroups: [{ actionGroupId: actionGroup.id }]
    }
  }
}

// ============================================================
// 7. Private Endpoints
// ============================================================

module peOpenAI 'modules/private-endpoint.bicep' = {
  name: 'pe-openai'
  params: {
    name: '${prefix}-pe-aoai'
    location: location
    privateLinkServiceId: openAI.id
    groupIds: ['account']
    subnetId: network.outputs.privateEndpointSubnetId
    privateDnsZoneIds: [
      network.outputs.dnsZoneIds.openai
      network.outputs.dnsZoneIds.cognitiveservices
    ]
  }
}

module peAiHub 'modules/private-endpoint.bicep' = {
  name: 'pe-aihub'
  params: {
    name: '${prefix}-pe-hub'
    location: location
    privateLinkServiceId: aiHub.id
    groupIds: ['amlworkspace']
    subnetId: network.outputs.privateEndpointSubnetId
    privateDnsZoneIds: [
      network.outputs.dnsZoneIds.azureml
      network.outputs.dnsZoneIds.notebooks
    ]
  }
}

module peKeyVault 'modules/private-endpoint.bicep' = {
  name: 'pe-keyvault'
  params: {
    name: '${prefix}-pe-kv'
    location: location
    privateLinkServiceId: keyVault.id
    groupIds: ['vault']
    subnetId: network.outputs.privateEndpointSubnetId
    privateDnsZoneIds: [network.outputs.dnsZoneIds.keyvault]
  }
}

module peStorage 'modules/private-endpoint.bicep' = {
  name: 'pe-storage-blob'
  params: {
    name: '${prefix}-pe-blob'
    location: location
    privateLinkServiceId: storageAccount.id
    groupIds: ['blob']
    subnetId: network.outputs.privateEndpointSubnetId
    privateDnsZoneIds: [network.outputs.dnsZoneIds.blob]
  }
}

module peStorageFile 'modules/private-endpoint.bicep' = {
  name: 'pe-storage-file'
  params: {
    name: '${prefix}-pe-file'
    location: location
    privateLinkServiceId: storageAccount.id
    groupIds: ['file']
    subnetId: network.outputs.privateEndpointSubnetId
    privateDnsZoneIds: [network.outputs.dnsZoneIds.file]
  }
}

module peCosmos 'modules/private-endpoint.bicep' = {
  name: 'pe-cosmos'
  params: {
    name: '${prefix}-pe-cosmos'
    location: location
    privateLinkServiceId: cosmosDb.id
    groupIds: ['Sql']
    subnetId: network.outputs.privateEndpointSubnetId
    privateDnsZoneIds: [network.outputs.dnsZoneIds.cosmos]
  }
}

module peAcr 'modules/private-endpoint.bicep' = {
  name: 'pe-acr'
  params: {
    name: '${prefix}-pe-acr'
    location: location
    privateLinkServiceId: acr.id
    groupIds: ['registry']
    subnetId: network.outputs.privateEndpointSubnetId
    privateDnsZoneIds: [network.outputs.dnsZoneIds.acr]
  }
}

// ============================================================
// 8. Outputs
// ============================================================

output logAnalyticsId string = logAnalytics.id
output logAnalyticsWorkspaceId string = logAnalytics.properties.customerId
output appInsightsConnectionString string = appInsights.properties.ConnectionString
output appInsightsInstrumentationKey string = appInsights.properties.InstrumentationKey
output openAIEndpoint string = openAI.properties.endpoint
output keyVaultUri string = keyVault.properties.vaultUri
output cosmosEndpoint string = cosmosDb.properties.documentEndpoint
output aiHubId string = aiHub.id
output aiProjectId string = aiProject.id
output aiProjectEndpoint string = '${openAI.properties.endpoint}api/projects/${aiProject.name}'
output grafanaEndpoint string = grafana.properties.endpoint
output acrLoginServer string = acr.properties.loginServer
output singleAgentFqdn string = singleAgentApp.properties.configuration.ingress.fqdn
output multiAgentFqdn string = multiAgentApp.properties.configuration.ingress.fqdn
output containerAppEnvId string = containerAppEnv.id
output vnetId string = network.outputs.vnetId
