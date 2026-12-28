<#
.SYNOPSIS
    Deletes the whole lab so it stops costing money.
.DESCRIPTION
    Only deletes a resource group that Deploy-Lab.ps1 created.
.EXAMPLE
    ./Remove-Lab.ps1
#>
[CmdletBinding()]
param(
    [string]$ResourceGroup = 'rg-fslogix-lab'
)

if ((az group exists --name $ResourceGroup) -ne 'true') {
    Write-Host "$ResourceGroup does not exist. Nothing to delete."
    return
}

$purpose = az group show --name $ResourceGroup --query tags.purpose --output tsv
if ($purpose -ne 'fslogix-lab') {
    Write-Warning "$ResourceGroup was not made by Deploy-Lab.ps1, so it was left alone."
    return
}

if ((Read-Host "Type DELETE to remove everything in $ResourceGroup") -ne 'DELETE') {
    Write-Host 'Nothing was deleted.'
    return
}

az group delete --name $ResourceGroup --yes
if ($LASTEXITCODE -eq 0) { Write-Host 'The lab is gone.' }
else { Write-Warning 'The delete did not finish. Check the resource group in the Azure portal.' }
