# Runs on DESK01 during deployment. Creates the test user and sets up FSLogix.
param(
    [Parameter(Mandatory = $true)]
    [string]$LabUserPassword,

    [Parameter(Mandatory = $true)]
    [string]$AdminUser
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
$secure = ConvertTo-SecureString $LabUserPassword -AsPlainText -Force

if (Get-LocalUser -Name labuser -ErrorAction SilentlyContinue) {
    Set-LocalUser -Name labuser -Password $secure
}
else {
    New-LocalUser -Name labuser -Password $secure -PasswordNeverExpires -Description 'FSLogix lab user' | Out-Null
}
Add-LocalGroupMember -Group 'Users' -Member labuser -ErrorAction SilentlyContinue
Add-LocalGroupMember -Group 'Remote Desktop Users' -Member labuser -ErrorAction SilentlyContinue

# Download and install the latest FSLogix.
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$work = 'C:\LabSetup'
New-Item -Path $work -ItemType Directory -Force | Out-Null
Invoke-WebRequest -Uri 'https://aka.ms/fslogix_download' -OutFile "$work\fslogix.zip" -UseBasicParsing
Expand-Archive -Path "$work\fslogix.zip" -DestinationPath "$work\fslogix" -Force

$installer = Get-ChildItem -Path "$work\fslogix" -Recurse -Filter FSLogixAppsSetup.exe |
    Where-Object { $_.FullName -like '*\x64\*' } | Select-Object -First 1
if (-not $installer) { throw 'The FSLogix installer was not in the download.' }

if ((Get-AuthenticodeSignature -FilePath $installer.FullName).Status -ne 'Valid') {
    throw 'The FSLogix installer is not signed correctly.'
}

$run = Start-Process -FilePath $installer.FullName -ArgumentList '/install', '/quiet', '/norestart' -Wait -PassThru
if ($run.ExitCode -notin 0, 3010) { throw "FSLogix setup failed with exit code $($run.ExitCode)." }

# Keep the admin account out of FSLogix so it always has a normal local profile.
Add-LocalGroupMember -Group 'FSLogix Profile Exclude List' -Member $AdminUser -ErrorAction SilentlyContinue

$key = 'HKLM:\SOFTWARE\FSLogix\Profiles'
if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
New-ItemProperty -Path $key -Name Enabled -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty -Path $key -Name VHDLocations -PropertyType String -Value '\\FILE01\Profiles' -Force | Out-Null
New-ItemProperty -Path $key -Name VolumeType -PropertyType String -Value 'vhdx' -Force | Out-Null
New-ItemProperty -Path $key -Name DeleteLocalProfileWhenVHDShouldApply -PropertyType DWord -Value 1 -Force | Out-Null

# Give up sooner when a profile can't attach, so each test is quicker.
New-ItemProperty -Path $key -Name LockedRetryCount -PropertyType DWord -Value 3 -Force | Out-Null
New-ItemProperty -Path $key -Name LockedRetryInterval -PropertyType DWord -Value 15 -Force | Out-Null

Write-Output 'DESK01 is ready.'
