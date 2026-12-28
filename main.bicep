// FSLogix practice lab: FILE01 holds the profiles, DESK01 is where the user signs in.

@description('Where to build the lab.')
param location string = resourceGroup().location

@description('Size of both VMs.')
param vmSize string = 'Standard_B2s'

@description('Your public IPv4 address. Only this address can use Remote Desktop.')
param myIp string

@description('Admin account for both VMs.')
param adminUsername string = 'labadmin'

@secure()
param adminPassword string

@secure()
param labUserPassword string

var image = {
  publisher: 'MicrosoftWindowsServer'
  offer: 'WindowsServer'
  sku: '2022-datacenter-g2'
  version: 'latest'
}

resource nsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'lab-nsg'
  location: location
  properties: {
    securityRules: [
      {
        name: 'AllowRdpFromMyIp'
        properties: {
          priority: 1000
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: '${myIp}/32'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '3389'
        }
      }
    ]
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'lab-vnet'
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.10.0.0/24'
      ]
    }
    subnets: [
      {
        name: 'lab'
        properties: {
          addressPrefix: '10.10.0.0/24'
          // FILE01 has no public address, but the setup script needs a way out.
          defaultOutboundAccess: true
          networkSecurityGroup: {
            id: nsg.id
          }
        }
      }
    ]
  }
}

resource deskIp 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'DESK01-ip'
  location: location
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource fileNic 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: 'FILE01-nic'
  location: location
  properties: {
    ipConfigurations: [
      {
        name: 'main'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: vnet.properties.subnets[0].id
          }
        }
      }
    ]
  }
}

resource deskNic 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: 'DESK01-nic'
  location: location
  properties: {
    ipConfigurations: [
      {
        name: 'main'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: vnet.properties.subnets[0].id
          }
          publicIPAddress: {
            id: deskIp.id
          }
        }
      }
    ]
  }
}

resource file01 'Microsoft.Compute/virtualMachines@2024-03-01' = {
  name: 'FILE01'
  location: location
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: 'FILE01'
      adminUsername: adminUsername
      adminPassword: adminPassword
    }
    storageProfile: {
      imageReference: image
      osDisk: {
        createOption: 'FromImage'
        deleteOption: 'Delete'
        managedDisk: {
          storageAccountType: 'StandardSSD_LRS'
        }
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: fileNic.id
        }
      ]
    }
  }
}

resource desk01 'Microsoft.Compute/virtualMachines@2024-03-01' = {
  name: 'DESK01'
  location: location
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: 'DESK01'
      adminUsername: adminUsername
      adminPassword: adminPassword
    }
    storageProfile: {
      imageReference: image
      osDisk: {
        createOption: 'FromImage'
        deleteOption: 'Delete'
        managedDisk: {
          storageAccountType: 'StandardSSD_LRS'
        }
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: deskNic.id
        }
      ]
    }
  }
}

resource setupFile 'Microsoft.Compute/virtualMachines/runCommands@2024-03-01' = {
  parent: file01
  name: 'setup'
  location: location
  properties: {
    source: {
      script: loadTextContent('setup/Setup-FILE01.ps1')
    }
    protectedParameters: [
      {
        name: 'LabUserPassword'
        value: labUserPassword
      }
    ]
    timeoutInSeconds: 1200
    treatFailureAsDeploymentFailure: true
  }
}

resource setupDesk 'Microsoft.Compute/virtualMachines/runCommands@2024-03-01' = {
  parent: desk01
  name: 'setup'
  location: location
  dependsOn: [
    setupFile
  ]
  properties: {
    source: {
      script: loadTextContent('setup/Setup-DESK01.ps1')
    }
    parameters: [
      {
        name: 'AdminUser'
        value: adminUsername
      }
    ]
    protectedParameters: [
      {
        name: 'LabUserPassword'
        value: labUserPassword
      }
    ]
    timeoutInSeconds: 1800
    treatFailureAsDeploymentFailure: true
  }
}

output deskPublicIp string = deskIp.properties.ipAddress
