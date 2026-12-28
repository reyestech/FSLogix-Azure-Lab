<#
.SYNOPSIS
    Breaks the lab on purpose, or puts it back.
.DESCRIPTION
    Sign out of labuser first. DESK01 restarts after each change.
.PARAMETER Fault
    Break one specific thing: ShareAccess, WrongPath, Disabled or SmbBlocked.
.PARAMETER Mystery
    Break something at random without saying what.
.PARAMETER Reveal
    Show what the last mystery was.
.PARAMETER Fix
    Put everything back to working.
.EXAMPLE
    ./Set-LabFault.ps1 -Mystery
.EXAMPLE
    ./Set-LabFault.ps1 -Fix
#>
[CmdletBinding(DefaultParameterSetName = 'Mystery')]
param(
    [Parameter(ParameterSetName = 'Fault', Mandatory = $true)]
    [ValidateSet('ShareAccess', 'WrongPath', 'Disabled', 'SmbBlocked')]
    [string]$Fault,

    [Parameter(ParameterSetName = 'Mystery')]
    [switch]$Mystery,

    [Parameter(ParameterSetName = 'Reveal', Mandatory = $true)]
    [switch]$Reveal,

    [Parameter(ParameterSetName = 'Fix', Mandatory = $true)]
    [switch]$Fix,

    [string]$ResourceGroup = 'rg-fslogix-lab'
)

# Running it with no choice should never break anything by surprise.
if (-not ($Fault -or $Mystery -or $Reveal -or $Fix)) {
    Write-Host 'Choose one: -Mystery, -Fault <name>, -Reveal or -Fix'
    return
}

$answerFile = Join-Path $PSScriptRoot '.lab-fault'

$faults = @{
    ShareAccess = @{
        Vm     = 'FILE01'
        Script = 'Block-SmbShareAccess -Name Profiles -AccountName labuser -Force | Out-Null'
        Answer = 'labuser was blocked on the Profiles share.'
    }
    WrongPath   = @{
        Vm     = 'DESK01'
        Script = 'Set-ItemProperty -Path HKLM:\SOFTWARE\FSLogix\Profiles -Name VHDLocations -Value \\FILE01\Profile'
        Answer = 'VHDLocations pointed to \\FILE01\Profile instead of \\FILE01\Profiles.'
    }
    Disabled    = @{
        Vm     = 'DESK01'
        Script = 'Set-ItemProperty -Path HKLM:\SOFTWARE\FSLogix\Profiles -Name Enabled -Value 0'
        Answer = 'FSLogix was turned off (Enabled = 0).'
    }
    SmbBlocked  = @{
        Vm     = 'FILE01'
        Script = 'New-NetFirewallRule -DisplayName LAB-BLOCK-SMB -Direction Inbound -Protocol TCP -LocalPort 445 -Action Block | Out-Null'
        Answer = 'The firewall on FILE01 was blocking port 445.'
    }
}

$repairs = @{
    FILE01 = @'
Unblock-SmbShareAccess -Name Profiles -AccountName labuser -Force -ErrorAction SilentlyContinue | Out-Null
Get-NetFirewallRule -DisplayName LAB-BLOCK-SMB -ErrorAction SilentlyContinue | Remove-NetFirewallRule
'@
    DESK01 = @'
Set-ItemProperty -Path HKLM:\SOFTWARE\FSLogix\Profiles -Name Enabled -Value 1
Set-ItemProperty -Path HKLM:\SOFTWARE\FSLogix\Profiles -Name VHDLocations -Value \\FILE01\Profiles
'@
}

function Invoke-OnVm {
    param([string]$Vm, [string]$Script)

    # Passing a file avoids quoting problems between PowerShell and Azure CLI.
    $file = Join-Path ([System.IO.Path]::GetTempPath()) "lab-$Vm.ps1"
    $body = '$ErrorActionPreference = "Stop"' + "`n" + $Script + "`n" + 'Write-Output "LAB-STEP-OK"'
    Set-Content -Path $file -Value $body -Encoding ascii
    $output = az vm run-command invoke --resource-group $ResourceGroup --name $Vm --command-id RunPowerShellScript --scripts "@$file" --query 'value[0].message' --output tsv
    Remove-Item -Path $file -ErrorAction SilentlyContinue
    return (($output -join "`n") -match 'LAB-STEP-OK')
}

if ($Reveal) {
    if (Test-Path $answerFile) { Write-Host $faults[(Get-Content $answerFile -TotalCount 1).Trim()].Answer }
    else { Write-Host 'No mystery is saved right now.' }
    return
}

if ($Fix) {
    foreach ($vm in 'FILE01', 'DESK01') {
        if (-not (Invoke-OnVm -Vm $vm -Script $repairs[$vm])) {
            Write-Warning "Could not repair $vm. Check that it is running, then try again."
            return
        }
    }
    az vm restart --resource-group $ResourceGroup --name DESK01 --output none
    Remove-Item -Path $answerFile -ErrorAction SilentlyContinue
    Write-Host 'Everything is back to working. Sign in as labuser to check.'
    return
}

$pick = $Fault
if (-not $pick) { $pick = $faults.Keys | Get-Random }

if (-not (Invoke-OnVm -Vm $faults[$pick].Vm -Script $faults[$pick].Script)) {
    Write-Warning 'Nothing was broken. Check that both VMs are running, then try again.'
    return
}
Set-Content -Path $answerFile -Value $pick
az vm restart --resource-group $ResourceGroup --name DESK01 --output none

if ($Fault) { Write-Host $faults[$pick].Answer }
else { Write-Host 'Something is broken. Sign in as labuser and work the case. Use -Reveal to check your answer.' }
