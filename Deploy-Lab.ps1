<#
.SYNOPSIS
    Builds the FSLogix practice lab in Azure.
.DESCRIPTION
    Creates one resource group with two Windows Server VMs, sets up the profile
    share and FSLogix, then shows how to sign in. This costs money while it runs.
.PARAMETER MyIp
    Your public IPv4 address. Only this address can use Remote Desktop.
.PARAMETER ResourceGroup
    Name of the new resource group. Default is rg-fslogix-lab.
.PARAMETER Location
    Azure region. Default is eastus.
.PARAMETER Size
    VM size for both VMs. Default is Standard_B2s.
.EXAMPLE
    ./Deploy-Lab.ps1 -MyIp 203.0.113.10
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^(\d{1,3}\.){3}\d{1,3}$')]
    [string]$MyIp,

    [string]$ResourceGroup = 'rg-fslogix-lab',
    [string]$Location = 'eastus',
    [string]$Size = 'Standard_B2s'
)

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    Write-Warning 'Azure CLI was not found. Use Azure Cloud Shell, or install Azure CLI first.'
    return
}

$subscription = az account show --query name -o tsv
if ($LASTEXITCODE -ne 0) {
    Write-Warning 'You are not signed in. Run: az login'
    return
}

if ((az group exists --name $ResourceGroup) -eq 'true') {
    Write-Warning "$ResourceGroup already exists. Run Remove-Lab.ps1 first, or choose another name."
    return
}

Write-Host "Subscription:   $subscription"
Write-Host "Resource group: $ResourceGroup in $Location"
Write-Host "VMs:            FILE01 and DESK01, $Size"
Write-Host 'This costs money until you run Remove-Lab.ps1.'
if ((Read-Host 'Type YES to build it') -ne 'YES') {
    Write-Host 'Nothing was created.'
    return
}

# Random passwords for a short-lived lab. Letters and numbers only, so they paste cleanly.
$adminPassword = 'Adm7' + [guid]::NewGuid().ToString('N').Substring(0, 16)
$labPassword   = 'Lab7' + [guid]::NewGuid().ToString('N').Substring(0, 16)

az group create --name $ResourceGroup --location $Location --tags purpose=fslogix-lab --output none
if ($LASTEXITCODE -ne 0) { Write-Warning 'Could not create the resource group.'; return }

Write-Host 'Building the lab. Leave this window open.'
$template = Join-Path $PSScriptRoot 'main.bicep'
$deskIp = az deployment group create --resource-group $ResourceGroup --name fslogix-lab --template-file $template `
    --parameters "myIp=$MyIp" "vmSize=$Size" "adminPassword=$adminPassword" "labUserPassword=$labPassword" `
    --query properties.outputs.deskPublicIp.value --output tsv
if ($LASTEXITCODE -ne 0) {
    Write-Warning 'The build did not finish. Read the error above, then run Remove-Lab.ps1 so nothing keeps charging.'
    return
}

Write-Host 'Restarting DESK01 to finish the FSLogix setup.'
az vm restart --resource-group $ResourceGroup --name DESK01 --output none

# A safety net in case the lab is forgotten. 0500 UTC is 11 PM Central in winter.
foreach ($vm in 'FILE01', 'DESK01') {
    az vm auto-shutdown --resource-group $ResourceGroup --name $vm --time 0500 --output none
    if ($LASTEXITCODE -ne 0) { Write-Warning "Auto-shutdown is not set for $vm. Remember to stop it yourself." }
}

Write-Host ''
Write-Host 'The lab is ready. Save these now, because they are not shown again.' -ForegroundColor Green
Write-Host "  Remote Desktop to: $deskIp"
Write-Host "  Test user:  DESK01\labuser    $labPassword"
Write-Host "  Admin:      DESK01\labadmin   $adminPassword"
