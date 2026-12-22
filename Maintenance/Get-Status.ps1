# VueOn Windows Player v1.0.0 - read-only maintenance and RMM health report.
# Never prints passwords, LSA secrets or pairing tokens.
#Requires -Version 5.1
[CmdletBinding()]
param([switch]$AsJson)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Optional-Property($InputObject, [string]$Name) {
    if ($null -eq $InputObject) { return $null }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}

$root = Join-Path $env:ProgramData 'VueOnPlayer'
$reportPath = Join-Path $root 'deployment-report.json'
$installed = Test-Path -LiteralPath $reportPath -PathType Leaf
$version = if (Test-Path -LiteralPath (Join-Path $root 'Runtime\Start-VueOn.ps1')) { 'Installed (inspect report)' } else { 'Not installed' }
$installReport = $null
if ($installed) {
    try {
        $installReport = Get-Content -LiteralPath $reportPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        $version = [string](Optional-Property $installReport 'Version')
    } catch {
        $version = 'Report unreadable'
    }
}
$winlogonPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
$registry = Get-ItemProperty -LiteralPath $winlogonPath -ErrorAction SilentlyContinue
$username = [string](Optional-Property $registry 'DefaultUserName')
$domain = [string](Optional-Property $registry 'DefaultDomainName')
$enabled = ([string](Optional-Property $registry 'AutoAdminLogon') -eq '1')
$player = Get-LocalUser -Name 'VueOnPlayer' -ErrorAction SilentlyContinue
$playerSid = if ($null -ne $player) { $player.SID.Value } else { '' }
$desktop = $null
if ($playerSid) {
    $key = 'Registry::HKEY_USERS\' + $playerSid + '\Control Panel\Desktop'
    if (Test-Path -LiteralPath $key) {
        $desktop = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
    }
}
$task = Get-ScheduledTask -TaskName 'VueOnPlayer-Start' -ErrorAction SilentlyContinue
$taskInfo = if ($null -ne $task) {
    Get-ScheduledTaskInfo -TaskName 'VueOnPlayer-Start' -ErrorAction SilentlyContinue
} else { $null }

$watchdog = $false
$edge = $false
$processes = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='msedge.exe'" -ErrorAction SilentlyContinue)
foreach ($process in $processes) {
    $cmd = [string]$process.CommandLine
    if ($cmd -match '(?i)Runtime[\\/]+Start-VueOn\.ps1') { $watchdog = $true }
    if ($cmd -match '(?i)--user-data-dir=.*[\\/]VueOn[\\/]EdgeProfile' -and
        $cmd -match '(?i)portal\.vueon\.app[\\/]pair') {
        $edge = $true
    }
}
$log = $null
if ($playerSid) {
    $profile = Get-ItemProperty -LiteralPath ('HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\' + $playerSid) -ErrorAction SilentlyContinue
    $rawProfilePath = [string](Optional-Property $profile 'ProfileImagePath')
    if ($rawProfilePath) {
        $profilePath = [Environment]::ExpandEnvironmentVariables($rawProfilePath)
        $candidate = Join-Path $profilePath 'AppData\Local\VueOn\VueOn-Watchdog.log'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $log = Get-Item -LiteralPath $candidate -ErrorAction SilentlyContinue
        }
    }
}

$state = [pscustomobject][ordered]@{
    Computer = $env:COMPUTERNAME
    Version = $version
    Installed = $installed
    PlayerAccountExists = ($null -ne $player)
    PlayerAccountEnabled = ($null -ne $player -and $player.Enabled)
    AutoLoginEnabled = $enabled
    AutoLoginAccount = $username
    AutoLoginDomain = $domain
    AutoLoginMatchesPlayer = ($enabled -and $username -ieq 'VueOnPlayer' -and
        ($domain -eq '' -or $domain -ieq $env:COMPUTERNAME))
    ScheduledTaskPresent = ($null -ne $task)
    ScheduledTaskState = if ($null -ne $task) { [string]$task.State } else { 'Missing' }
    LastTaskResult = Optional-Property $taskInfo 'LastTaskResult'
    WatchdogProcessDetected = $watchdog
    ViewerProcessDetected = $edge
    ScreensaverProfileLoaded = ($null -ne $desktop)
    PlayerScreenSaverEnabled = Optional-Property $desktop 'ScreenSaveActive'
    PlayerScreenSaverSecure = Optional-Property $desktop 'ScreenSaverIsSecure'
    PlayerScreenSaverTimeout = Optional-Property $desktop 'ScreenSaveTimeOut'
    MaintenanceEnabled = (Test-Path -LiteralPath (Join-Path $root 'maintenance.flag'))
    LastWatchdogLogUtc = if ($null -ne $log) { $log.LastWriteTimeUtc.ToString('o') } else { $null }
    ReportPath = $reportPath
    PlayerPairing = 'Requires portal/on-screen verification'
}
if ($AsJson) {
    $state | ConvertTo-Json -Depth 4
} else {
    $state | Format-List
    Write-Host 'NOTE: A running Edge process does not prove active VueOn playback.'
}
