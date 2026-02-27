@description('Azure region')
param location string

@description('Vnet Name')
param virtualNetworkName string
param PEsnName string
param websnName string
param bastsnName string

@description('VM name')
param vmNamePrefix string

param vmssName string

@description('VM name')
param nicNamePrefix string

@description('Admin username')
param adminUsername string

@description('Public IP Name')
param LBpublicIPAddressName string
param bastpublicIPAddressName string

@description('NSG Name')
param webnetworkSecurityGroupName string
param LBnetworkSecurityGroupName string
param datanetworkSecurityGroupName string

@description('Subnet ranges')
param vnetAddrRange string
param PEsnAddrRange string
param websnAddrRange string
param bastsnAddrRange string

@description('Update dependencies, install nginx and start the service')
param userData string

@description('The name of the Bastion host')
param bastionHostName string

@description('LB Name')
param lbname string

param sharename string

param sqlservername string

@secure()
param sqlAdminPassword string

@secure()
param vmAdminPassword string

param LAname string

param fsprivateEndpointName string

param fsprivateDnsZoneName string

param dbprivateEndpointName string

param dbprivateDnsZoneName string

resource kv 'Microsoft.KeyVault/vaults@2023-07-01' existing = {
  name: 'g1p2-v3-prod'
}

resource existingManagedIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' existing = {
  name: 'vmss-p2-identity'
  scope: resourceGroup()
}

resource webnetworkSecurityGroup 'Microsoft.Network/networkSecurityGroups@2023-09-01' = {
  name:  webnetworkSecurityGroupName
  location: location
  properties: {
    securityRules: [
      {
        name: 'Allow-Inbound-LB-V2'
        properties: {
          priority: 110
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: 'Internet'
          sourcePortRange: '*'
          destinationAddressPrefix: websnAddrRange
          destinationPortRange: '80'
        }
      }
      {
      name: 'Allow-Inbound-Fileshare'
        properties: {
          priority: 120
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: PEsnAddrRange
          sourcePortRange: '*'
          destinationAddressPrefix: websnAddrRange
          destinationPortRange: '445'
        }
      }
      {
      name: 'Allow-Inbound-SQL'
        properties: {
          priority: 130
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: PEsnAddrRange
          sourcePortRange: '*'
          destinationAddressPrefix: websnAddrRange
          destinationPortRange: '1433'
        }
      }
      {
      name: 'Allow-Health-Probe-Inbound'
        properties: {
          priority: 140
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: '168.63.129.16/32'
          sourcePortRange: '*'
          destinationAddressPrefix: websnAddrRange
          destinationPortRange: '80'
        }
      }
      {
      name: 'Allow-Inbound-Bastion'
        properties: {
          priority: 150
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: bastsnAddrRange
          sourcePortRange: '*'
          destinationAddressPrefix: websnAddrRange
          destinationPortRange: '22'
        }
      }
      {
      name: 'Allow-Outbound-Fileshare'
        properties: {
          priority: 160
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Outbound'
          sourceAddressPrefix: websnAddrRange
          sourcePortRange: '*'
          destinationAddressPrefix: PEsnAddrRange
          destinationPortRange: '445'
        }
      }
    ]
  }
}

resource LBnetworkSecurityGroup 'Microsoft.Network/networkSecurityGroups@2023-09-01' = {
  name:  LBnetworkSecurityGroupName
  location: location
  properties: {
    securityRules: [
      {
        name: 'Allow-Internet'
        properties: {
          priority: 110
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: 'Internet'
          sourcePortRange: '*'
          destinationAddressPrefix: 'AzureLoadBalancer'
          destinationPortRanges: [
            '80'
            '443'
          ]
        }
      }
    ]
  }
}

resource datanetworkSecurityGroup 'Microsoft.Network/networkSecurityGroups@2023-09-01' = {
  name:  datanetworkSecurityGroupName
  location: location
  properties: {
    securityRules: [
      {
        name: 'Allow-Inbound-Webtier-Database'
        properties: {
          priority: 110
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: websnAddrRange
          sourcePortRange: '*'
          destinationAddressPrefix: PEsnAddrRange
          destinationPortRange: '1433'
        }
      }
      {
        name: 'Allow-Inbound-Webtier-Fileshare'
        properties: {
          priority: 120
          protocol: 'Tcp'
          access: 'Allow'
          direction: 'Inbound'
          sourceAddressPrefix: websnAddrRange
          sourcePortRange: '*'
          destinationAddressPrefix: PEsnAddrRange
          destinationPortRange: '445'
        }
      }
    ]
  }
}

resource LBpublicIPAddress 'Microsoft.Network/publicIPAddresses@2023-09-01' = {
  name: LBpublicIPAddressName
  location: location
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
    publicIPAddressVersion: 'IPv4'
    deleteOption: 'Delete'
  }
}

resource bastpublicIPAddress 'Microsoft.Network/publicIPAddresses@2023-09-01' = {
  name: bastpublicIPAddressName
  location: location
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
    publicIPAddressVersion: 'IPv4'
    deleteOption: 'Delete'
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-07-01' = {
  name: virtualNetworkName
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [
        vnetAddrRange
      ]
    }
    subnets: [
      {
        name: PEsnName
        properties: {
          networkSecurityGroup: {
            id: datanetworkSecurityGroup.id
          }
          addressPrefix: PEsnAddrRange
        }
      }
      {
        name: websnName
        properties: {
          networkSecurityGroup: {
            id: webnetworkSecurityGroup.id
          }
          addressPrefix: websnAddrRange
          privateEndpointNetworkPolicies: 'Disabled'
          privateLinkServiceNetworkPolicies: 'Disabled'
        }
      }
      {
        name: bastsnName
        properties: {
          addressPrefix: bastsnAddrRange
          privateEndpointNetworkPolicies: 'Disabled'
          privateLinkServiceNetworkPolicies: 'Disabled'
        }
      }
    ]
  }
}

resource bastionHost 'Microsoft.Network/bastionHosts@2022-01-01' = {
  name: bastionHostName
  location: location
  sku: {
    name: 'Standard'
  }
  properties: {
    disableCopyPaste: false
    enableTunneling: true
    ipConfigurations: [
      {
        name: 'g1p2-bast-ipconf'
        properties: {
          subnet: {
            id: vnet.properties.subnets[2].id
          }
          publicIPAddress: {
            id: bastpublicIPAddress.id
          }
        }
      }
    ]
  }
}

resource virtualMachineScaleSet 'Microsoft.Compute/virtualMachineScaleSets@2023-03-01' = {
  name: vmssName
  location: location
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${existingManagedIdentity.id}': {}
    }
  }
  zones: [
    '1'
    '3'
  ]
  sku: {
    name: 'Standard_D2s_v3'
    tier: 'Standard'
    capacity: 2
  }
  
  properties: {
    additionalCapabilities: {
      hibernationEnabled: false
    }
    orchestrationMode: 'Flexible'
    platformFaultDomainCount: 1
    singlePlacementGroup: false
    upgradePolicy: {
      mode: 'Automatic'
      rollingUpgradePolicy: {
        maxBatchInstancePercent: 20
        maxUnhealthyInstancePercent: 20
        maxUnhealthyUpgradedInstancePercent: 20
        pauseTimeBetweenBatches: 'PT0S'
        maxSurge: false
        rollbackFailedInstancesOnPolicyBreach: false
      }
    }
    virtualMachineProfile: {
      
      diagnosticsProfile: {
        bootDiagnostics: {
          enabled: true
        }
      }
      extensionProfile: {
        extensions: [
          {
            name: 'HealthExtension'
            properties: {
              autoUpgradeMinorVersion: true
              enableAutomaticUpgrade: true
              publisher: 'Microsoft.ManagedServices'
              type: 'ApplicationHealthLinux'
              typeHandlerVersion: '1.0'
              settings: {
                protocol: 'http'
                port: 8080
                intervalInSeconds: 5
                numberOfProbes: 1
                requestPath: '8080'
              }
            }
          }
          {
            name: 'AzureMonitorLinuxAgent'
            properties: {
              publisher: 'Microsoft.Azure.Monitor'
              type: 'AzureMonitorLinuxAgent'
              typeHandlerVersion: '1.0'
              autoUpgradeMinorVersion: true
              enableAutomaticUpgrade: true
            }
          }
        ]
      }
      securityProfile: {
        uefiSettings: {
          secureBootEnabled: true
          vTpmEnabled: true
        }
        securityType: 'TrustedLaunch'
      }
      networkProfile: {
        networkApiVersion: '2023-09-01'
        networkInterfaceConfigurations: [
          {
            name: nicNamePrefix
            properties: {
              dnsSettings: {
                dnsServers: []
              }
              enableAcceleratedNetworking: false
              enableIPForwarding: false
              ipConfigurations: [
                {
                  name: 'VMSS-nic-ipconfig'
                  properties: {
                    loadBalancerBackendAddressPools: [
                    {
                      id: resourceId('Microsoft.Network/loadBalancers/backendAddressPools', 'G1P2-LB-V3', 'LB-bepool')
                    }
                    ]
                    primary: true
                    privateIPAddressVersion: 'IPv4'
                    subnet: {
                      id: vnet.properties.subnets[1].id
                    }
                  }
                }
              ]
              primary: true
              networkSecurityGroup: {
                id: webnetworkSecurityGroup.id
              }
            }
          }
        ]
      }
      osProfile: {
        adminUsername: adminUsername
        adminPassword: vmAdminPassword
        computerNamePrefix: vmNamePrefix
        linuxConfiguration: {
          disablePasswordAuthentication: false
          provisionVMAgent: true
        }
        secrets: []
        allowExtensionOperations: true
      }
      storageProfile: {
        imageReference: {
          offer: '0001-com-ubuntu-server-jammy'
          publisher: 'canonical'
          sku: '22_04-lts-gen2'
          version: 'latest'
        }
        osDisk: {
          caching: 'ReadWrite'
          createOption: 'FromImage'
          managedDisk: {
            storageAccountType: 'Premium_LRS'
          }
          osType: 'Linux'
          deleteOption: 'Delete'
          diskSizeGB: 30
        }
      }
      userData: userData
    }
  }
}
resource virtualMachineScaleSets_HealthExtension 'Microsoft.Compute/virtualMachineScaleSets/extensions@2024-11-01' = {
  parent: virtualMachineScaleSet
  name: 'HealthExtension'
  properties: {
    provisioningState: 'Succeeded'
    autoUpgradeMinorVersion: true
    enableAutomaticUpgrade: true
    publisher: 'Microsoft.ManagedServices'
    type: 'ApplicationHealthLinux'
    typeHandlerVersion: '1.0'
    settings: {
      protocol: 'http'
      port: 8080
      intervalInSeconds: 5
      numberOfProbes: 1
      requestPath: '8080'
    }
  }
}

resource autoscalehost 'Microsoft.Insights/autoscalesettings@2022-10-01' = {
  name: 'G1P2-autoscale'
  location: location
  properties: {
    name: 'G1P2-autoscale'
    targetResourceUri: virtualMachineScaleSet.id
    enabled: true
    profiles: [
      {
        name: 'Profile1'
        capacity: {
          minimum: '2'
          maximum: '5'
          default: '2'
        }
        rules: [
          {
            metricTrigger: {
              metricName: 'Percentage CPU'
              metricResourceUri: virtualMachineScaleSet.id
              timeGrain: 'PT1M'
              statistic: 'Average'
              timeWindow: 'PT5M'
              timeAggregation: 'Average'
              operator: 'GreaterThan'
              threshold: 70
            }
            scaleAction: {
              direction: 'Increase'
              type: 'ChangeCount'
              value: '1'
              cooldown: 'PT5M'
            }
          }
          {
            metricTrigger: {
              metricName: 'Percentage CPU'
              metricResourceUri: virtualMachineScaleSet.id
              timeGrain: 'PT1M'
              statistic: 'Average'
              timeWindow: 'PT5M'
              timeAggregation: 'Average'
              operator: 'LessThan'
              threshold: 30
            }
            scaleAction: {
              direction: 'Decrease'
              type: 'ChangeCount'
              value: '1'
              cooldown: 'PT5M'
            }
          }
        ]
      }
    ]
  }
}

resource kvRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(existingManagedIdentity.id, kv.id, 'Key Vault Secrets User')
  scope: kv
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4633458b-17de-408a-b874-0445c86b69e6')
    principalId: existingManagedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

resource LB 'Microsoft.Network/loadBalancers@2024-07-01' = {
  name: lbname
  location: location
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  properties: {
    frontendIPConfigurations: [
      {
        name: 'LB-feconf-1'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          publicIPAddress: {
            id: LBpublicIPAddress.id
          }
        }
      }
    ]
    backendAddressPools: [
      {
        name: 'LB-bepool'
      }
    ]
    loadBalancingRules: [
      {
        name: 'G1P2-lbrule-1'
        properties: {
          frontendIPConfiguration: {
            id: resourceId('Microsoft.Network/loadBalancers/frontendIpConfigurations', lbname, 'LB-feconf-1')   
          }
          frontendPort: 80
          backendPort: 80
          enableFloatingIP: false
          idleTimeoutInMinutes: 15
          protocol: 'Tcp'
          enableTcpReset: false
          loadDistribution: 'Default'
          disableOutboundSnat: true
          enableConnectionTracking: false
          backendAddressPool: {
            id: resourceId('Microsoft.Network/loadBalancers/backendAddressPools', lbname, 'LB-bepool')
          }
          probe: {
            id: resourceId('Microsoft.Network/loadBalancers/probes', lbname, 'G1P2-probe')
          }
        }
      }
    ]
    probes: [
      {
        name: 'G1P2-probe'
        properties: {
          protocol: 'Http'
          port: 80
          intervalInSeconds: 15
          numberOfProbes: 2
          probeThreshold: 1
          noHealthyBackendsBehavior: 'AllProbedDown'
        }
      }
    ]
    inboundNatRules: [
      {
        name: 'G1P2-natRule01'
        properties: {
          frontendIPConfiguration: {
            id: resourceId('Microsoft.Network/loadBalancers/frontendIpConfigurations', lbname, 'LB-feconf-1') 
          }
          frontendPort: 0
          backendPort: 22
          enableFloatingIP: false
          idleTimeoutInMinutes: 4
          protocol: 'Tcp'
          enableTcpReset: false
          frontendPortRangeStart: 50000
          frontendPortRangeEnd: 53599
          backendAddressPool: {
            id: resourceId('Microsoft.Network/loadBalancers/backendAddressPools', lbname, 'LB-bepool')
          }
        }
      }
    ]
    outboundRules: [
      {
        name: 'G1-P2-Outbound-LB'
        properties: {
          allocatedOutboundPorts: 12792
          protocol: 'All'
          enableTcpReset: false
          idleTimeoutInMinutes: 4
          backendAddressPool: {
            id: resourceId('Microsoft.Network/loadBalancers/backendAddressPools', lbname, 'LB-bepool')
          }
          frontendIPConfigurations: [
            {
              id: resourceId('Microsoft.Network/loadBalancers/frontendIpConfigurations', lbname, 'LB-feconf-1') 
            }
          ]
        }
      }
    ]

  }
}

resource storageAccount 'Microsoft.Storage/storageAccounts@2025-01-01' = {
  name: sharename
  location: location
  sku: {
    name: 'Standard_RAGRS'
    tier: 'Standard'
  }
  kind: 'StorageV2'
  properties: {
    dnsEndpointType: 'Standard'
    defaultToOAuthAuthentication: false
    publicNetworkAccess: 'Enabled'
    allowCrossTenantReplication: false
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
    allowSharedKeyAccess: true
    largeFileSharesState: 'Enabled'
    networkAcls: {
      resourceAccessRules: []
      bypass: 'AzureServices'
      virtualNetworkRules: []
      defaultAction: 'Deny'
    }
    supportsHttpsTrafficOnly: true
    encryption: {
      requireInfrastructureEncryption: false
      services: {
        file: {
          keyType: 'Account'
          enabled: true
        }
        blob: {
          keyType: 'Account'
          enabled: true
        }
      }
      keySource: 'Microsoft.Storage'
    }
    accessTier: 'Hot'
  }
}

resource sqlserver 'Microsoft.Sql/servers@2024-05-01-preview' = {
  name: sqlservername
  location: location
  kind: 'v12.0'
  properties: {
    administratorLogin: 'dbuser'
    administratorLoginPassword: sqlAdminPassword
    version: '12.0'
    minimalTlsVersion: '1.2'
    publicNetworkAccess: 'Enabled'
    restrictOutboundNetworkAccess: 'Disabled'
  }
}

resource G1P2_db 'Microsoft.Sql/servers/databases@2024-05-01-preview' = {
  parent: sqlserver
  name: 'G1P2-db'
  location: location
  sku: {
    name: 'GP_S_Gen5'
    tier: 'GeneralPurpose'
    family: 'Gen5'
    capacity: 1
  }
  kind: 'v12.0,user,vcore,serverless'
  properties: {
    collation: 'SQL_Latin1_General_CP1_CI_AS'
    maxSizeBytes: 34359738368
    catalogCollation: 'SQL_Latin1_General_CP1_CI_AS'
    zoneRedundant: false
    readScale: 'Disabled'
    autoPauseDelay: 60
    requestedBackupStorageRedundancy: 'Local'
    minCapacity: json('0.5')
    maintenanceConfigurationId: '/subscriptions/a4798492-bf46-4bbc-8b0d-d821502196da/providers/Microsoft.Maintenance/publicMaintenanceConfigurations/SQL_Default'
    isLedgerOn: false
    availabilityZone: 'NoPreference'
  }
}

resource LA 'Microsoft.OperationalInsights/workspaces@2025-07-01' = {
  location: location
  name: LAname
  properties: {
    features: {
      legacy: 0
      searchVersion: 1
      enableLogAccessUsingOnlyResourcePermissions: true
    }
    publicNetworkAccessForIngestion: 'Enabled'
    publicNetworkAccessForQuery: 'Enabled'
    retentionInDays: 30
    sku: {
      name: 'pergb2018'
    }
    workspaceCapping: {
       dailyQuotaGb: json('-1')
    }
  }
  tags: {
    createdBy: 'group1'
  }
}

resource apacheLogTable 'Microsoft.OperationalInsights/workspaces/tables@2025-02-01' = {
  parent: LA
  name: 'g1p2ApacheAccessLogTable_CL'
  properties: {
    totalRetentionInDays: 30
    plan: 'Analytics'
    schema: {
      name: 'g1p2ApacheAccessLogTable_CL'
      columns: [
        {
          name: 'ip'
          type: 'string'
        }
        {
          name: 'timestamp'
          type: 'datetime'
        }
        {
          name: 'method'
          type: 'string'
        }
        {
          name: 'path'
          type: 'string'
        }
        {
          name: 'http_version'
          type: 'string'
        }
        {
          name: 'status'
          type: 'int'
        }
        {
          name: 'response_bytes'
          type: 'int'
        }
        {
          name: 'referrer'
          type: 'dynamic'
        }
        {
          name: 'user_agent'
          type: 'string'
        }
        {
          name: 'TimeGenerated'
          type: 'datetime'
        }
      ]
    }
    retentionInDays: 30
  }
}

resource sqlDbDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'g1p2-sqlLogs-V3-prod'
  scope: G1P2_db
  properties: {
    workspaceId: LA.id

    logs: [
      {
        category: 'SQLInsights'
        enabled: true
      }
      {
        category: 'AutomaticTuning'
        enabled: true
      }
      {
        category: 'QueryStoreRuntimeStatistics'
        enabled: true
      }
      {
        category: 'QueryStoreWaitStatistics'
        enabled: true
      }
      {
        category: 'Errors'
        enabled: true
      }
      {
        category: 'DatabaseWaitStatistics'
        enabled: true
      }
      {
        category: 'Timeouts'
        enabled: true
      }
      {
        category: 'Blocks'
        enabled: true
      }
      {
        category: 'Deadlocks'
        enabled: true
      }
    ]

    metrics: [
      {
        category: 'Basic'
        enabled: true
      }
    ]
  }
}

resource shareDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'g1p2-fileshare-V3-prod'
  scope: G1P2_db
  properties: {
    workspaceId: LA.id

    logs: [
      {
        category: 'StorageRead'
        enabled: true
      }
      {
        category: 'StorageWrite'
        enabled: true
      }
      {
        category: 'StorageDelete'
        enabled: true
      }
    ]

    metrics: [
      {
        category: 'Transaction'
        enabled: true
      }
    ]
  }
}

resource PLS 'microsoft.insights/privatelinkscopes@2021-07-01-preview' = {
  name: 'g1p2-PLS'
  location: 'global'
  properties: {
    accessModeSettings: {
      exclusions: []
      queryAccessMode: 'PrivateOnly'
      ingestionAccessMode: 'PrivateOnly'
    }
  }
}
 
resource fsprivateDnsZone 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: fsprivateDnsZoneName
  location: 'global'
}

resource fsdnsZoneLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  name: 'fs${virtualNetworkName}-link'
  parent: fsprivateDnsZone
  location: 'global'
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: vnet.id
    }
  }
}

resource fsprivateEndpoint 'Microsoft.Network/privateEndpoints@2023-05-01' = {
  name: fsprivateEndpointName
  location: location
  properties: {
    subnet: {
      id: vnet.properties.subnets[0].id
    }
    privateLinkServiceConnections: [
      {
        name: 'fileshare-connection'
        properties: {
          privateLinkServiceId: storageAccount.id
          groupIds: [
            'file'
          ]
        }
      }
    ]
  }
}

resource fsdnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-05-01' = {
  name: 'default'
  parent: fsprivateEndpoint
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'fileshare-dns'
        properties: {
          privateDnsZoneId: fsprivateDnsZone.id
        }
      }
    ]
  }
}

resource dbprivateDnsZone 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: dbprivateDnsZoneName
  location: 'global'
}

resource dbdnsZoneLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  name: 'db${virtualNetworkName}-link'
  parent: dbprivateDnsZone
  location: 'global'
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: vnet.id
    }
  }
}

resource dbprivateEndpoint 'Microsoft.Network/privateEndpoints@2023-05-01' = {
  name: dbprivateEndpointName
  location: location
  properties: {
    subnet: {
      id: vnet.properties.subnets[0].id
    }
    privateLinkServiceConnections: [
      {
        name: 'db-connection'
        properties: {
          privateLinkServiceId: sqlserver.id
          groupIds: [
            'sqlServer'
          ]
        }
      }
    ]
  }
}

resource dbdnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2023-05-01' = {
  name: 'default'
  parent: dbprivateEndpoint
  properties: {
    privateDnsZoneConfigs: [
      {
        name: 'db-dns'
        properties: {
          privateDnsZoneId: dbprivateDnsZone.id
        }
      }
    ]
  }
}
