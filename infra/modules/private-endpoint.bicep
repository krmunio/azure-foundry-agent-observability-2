// Private Endpoint 생성 공통 모듈

@description('Private Endpoint 이름')
param name string

@description('위치')
param location string

@description('대상 리소스 ID')
param privateLinkServiceId string

@description('그룹 ID (예: account, vault, blob 등)')
param groupIds array

@description('Private Endpoint를 배치할 서브넷 ID')
param subnetId string

@description('연결할 Private DNS Zone ID 목록')
param privateDnsZoneIds array

resource privateEndpoint 'Microsoft.Network/privateEndpoints@2024-01-01' = {
  name: name
  location: location
  properties: {
    subnet: { id: subnetId }
    privateLinkServiceConnections: [
      {
        name: name
        properties: {
          privateLinkServiceId: privateLinkServiceId
          groupIds: groupIds
        }
      }
    ]
  }
}

resource dnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-01-01' = {
  parent: privateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [for (zoneId, i) in privateDnsZoneIds: {
      name: 'config${i}'
      properties: {
        privateDnsZoneId: zoneId
      }
    }]
  }
}

output privateEndpointId string = privateEndpoint.id
