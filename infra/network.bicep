// VNet 및 Private Endpoint 구성
// AI Foundry Hub, OpenAI, Key Vault, Storage, Cosmos DB, ACR에 대한 Private Endpoint 생성

@description('리소스 접두사')
param prefix string

@description('위치')
param location string

@description('VNet CIDR')
param vnetAddressPrefix string = '10.0.0.0/16'

// ============================================================
// VNet & Subnets
// ============================================================

resource vnet 'Microsoft.Network/virtualNetworks@2024-01-01' = {
  name: '${prefix}-vnet'
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [vnetAddressPrefix]
    }
    subnets: [
      {
        name: 'snet-private-endpoints'
        properties: {
          addressPrefix: '10.0.1.0/24'
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
      {
        name: 'snet-container-apps'
        properties: {
          addressPrefix: '10.0.2.0/23'
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
      {
        name: 'snet-default'
        properties: {
          addressPrefix: '10.0.4.0/24'
        }
      }
    ]
  }
}

// ============================================================
// Private DNS Zones
// ============================================================

var privateDnsZones = [
  'privatelink.api.azureml.ms'
  'privatelink.notebooks.azure.net'
  'privatelink.openai.azure.com'
  'privatelink.cognitiveservices.azure.com'
  'privatelink.vaultcore.azure.net'
  'privatelink.blob.${environment().suffixes.storage}'
  'privatelink.file.${environment().suffixes.storage}'
  'privatelink.documents.azure.com'
  'privatelink.azurecr.io'
]

resource dnsZones 'Microsoft.Network/privateDnsZones@2024-06-01' = [for zone in privateDnsZones: {
  name: zone
  location: 'global'
}]

resource dnsZoneLinks 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = [for (zone, i) in privateDnsZones: {
  parent: dnsZones[i]
  name: '${prefix}-link'
  location: 'global'
  properties: {
    virtualNetwork: { id: vnet.id }
    registrationEnabled: false
  }
}]

// ============================================================
// Outputs
// ============================================================

output vnetId string = vnet.id
output privateEndpointSubnetId string = vnet.properties.subnets[0].id
output containerAppsSubnetId string = vnet.properties.subnets[1].id
output defaultSubnetId string = vnet.properties.subnets[2].id

output dnsZoneIds object = {
  azureml: dnsZones[0].id
  notebooks: dnsZones[1].id
  openai: dnsZones[2].id
  cognitiveservices: dnsZones[3].id
  keyvault: dnsZones[4].id
  blob: dnsZones[5].id
  file: dnsZones[6].id
  cosmos: dnsZones[7].id
  acr: dnsZones[8].id
}
