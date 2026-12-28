# Runs on FILE01 during deployment. Creates the test user and the profile share.
param(
    [Parameter(Mandatory = $true)]
    [string]$LabUserPassword
)

$ErrorActionPreference = 'Stop'
$secure = ConvertTo-SecureString $LabUserPassword -AsPlainText -Force

if (Get-LocalUser -Name labuser -ErrorAction SilentlyContinue) {
    Set-LocalUser -Name labuser -Password $secure
}
else {
    New-LocalUser -Name labuser -Password $secure -PasswordNeverExpires -Description 'FSLogix lab user' | Out-Null
}

New-Item -Path C:\Profiles -ItemType Directory -Force | Out-Null
icacls C:\Profiles /grant 'labuser:(OI)(CI)M' | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Could not set permissions on C:\Profiles.' }

if (-not (Get-SmbShare -Name Profiles -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name Profiles -Path C:\Profiles -ChangeAccess labuser -FullAccess Administrators | Out-Null
}

if (-not (Get-NetFirewallRule -DisplayName 'LAB-ALLOW-SMB' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName 'LAB-ALLOW-SMB' -Direction Inbound -Protocol TCP -LocalPort 445 -RemoteAddress LocalSubnet -Action Allow | Out-Null
}

Write-Output 'FILE01 is ready.'
