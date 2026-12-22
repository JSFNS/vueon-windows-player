# VueOn Windows Player v1.0.0 read-only health report.
# Run from PowerShell as administrator or SYSTEM for the fullest visibility.
# Does not change Windows security, pairing, accounts or power settings.
#Requires -Version 5.1
[CmdletBinding()]
param([switch]$Json)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Join-Path $env:ProgramData 'VueOnPlayer'
$reportPath = Join-Path $root 'deployment-report.json'
$winlogon = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
$registry = Get-ItemProperty -LiteralPath $winlogon -ErrorAction Stop
function Get-OptionalProperty {
    param([object]$Object,[string]$Name)
    if ($null -eq $Object) { return '' }
    $field = $Object.PSObject.Properties[$Name]
    if ($null -ne $field) { return [string]$field.Value }
    return ''
}

$loginName = Get-OptionalProperty -Object $registry -Name 'DefaultUserName'
$loginDomain = Get-OptionalProperty -Object $registry -Name 'DefaultDomainName'
$loginEnabled = (Get-OptionalProperty -Object $registry -Name 'AutoAdminLogon') -eq '1'
$task = Get-ScheduledTask -TaskName 'VueOnPlayer-Start' -ErrorAction SilentlyContinue
$taskState = if ($null -ne $task) { [string]$task.State } else { 'Missing' }

$account = Get-LocalUser -Name 'VueOnPlayer' -ErrorAction SilentlyContinue
$profileLoaded = $false
$screenSaver = 'Not checked (player profile unavailable)'
$secureSaver = 'Unknown'
$timeout = 'Unknown'
$watchdogLog = 'Unavailable'
$pairingProfile = 'Unavailable'

if ($null -ne $account) {
    $hive = 'Registry::HKEY_USERS\' + $account.SID.Value
    $profileLoaded = Test-Path -LiteralPath $hive
    if ($profileLoaded) {
        $desktop = Get-ItemProperty -LiteralPath ($hive + '\Control Panel\Desktop') -ErrorAction SilentlyContinue
        if ($null -ne $desktop) {
            $screenSaver = Get-OptionalProperty -Object $desktop -Name 'ScreenSaveActive'
            $secureSaver = Get-OptionalProperty -Object $desktop -Name 'ScreenSaverIsSecure'
            $timeout = Get-OptionalProperty -Object $desktop -Name 'ScreenSaveTimeOut'
        }
    }

    $profileKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\' + $account.SID.Value
    $profile = Get-ItemProperty -LiteralPath $profileKey -ErrorAction SilentlyContinue
    if ($null -ne $profile) {
        $path = [Environment]::ExpandEnvironmentVariables([string]$profile.ProfileImagePath)
        $watchdogLog = Join-Path $path 'AppData\Local\VueOn\VueOn-Watchdog.log'
        $pairingProfile = Join-Path $path 'AppData\Local\VueOn\EdgeProfile'
    }
}

$lastBoot = (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
$latestUnexpected = Get-WinEvent -FilterHashtable @{
    LogName = 'System'
    Id = 41,6008
    StartTime = (Get-Date).AddDays(-14)
} -MaxEvents 1 -ErrorAction SilentlyContinue
$edge = @(Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" -ErrorAction SilentlyContinue)
$viewers = @($edge | Where-Object {
    $line = [string]$_.CommandLine
    $line.Contains('EdgeProfile') -and $line.Contains('--app=')
})
$machineInactivity = Get-OptionalProperty -Object (
    Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue
) -Name 'InactivityTimeoutSecs'
$reportVersion = ''
if (Test-Path -LiteralPath $reportPath -PathType Leaf) {
    try {
        $reportVersion = [string]((Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json).Version)
    } catch { $reportVersion = 'Unreadable' }
}

$state = [ordered]@{
    Computer = $env:COMPUTERNAME
    Installed = (Test-Path -LiteralPath $reportPath -PathType Leaf)
    InstalledVersion = $reportVersion
    PlayerAccountPresent = ($null -ne $account)
    PlayerAccountEnabled = ($null -ne $account -and $account.Enabled)
    AutoLoginEnabled = $loginEnabled
    AutoLoginUser = $loginName
    AutoLoginDomain = $loginDomain
    StartupTaskPresent = ($null -ne $task)
    StartupTaskState = $taskState
    MaintenanceMode = (Test-Path -LiteralPath (Join-Path $root 'maintenance.flag'))
    PlayerProfileLoaded = $profileLoaded
    ScreenSaverActive = $screenSaver
    SecureScreenSaver = $secureSaver
    ScreenSaverTimeoutSeconds = $timeout
    MachineInactivityLimitSeconds = $machineInactivity
    ViewerProcessCount = $viewers.Count
    EdgePairingProfileExists = (Test-Path -LiteralPath $pairingProfile -PathType Container)
    WatchdogLogExists = (Test-Path -LiteralPath $watchdogLog -PathType Leaf)
    LastBoot = $lastBoot
    LastUnexpectedShutdownEvent = if ($null -ne $latestUnexpected) { $latestUnexpected.TimeCreated } else { $null }
    PairingAndContent = 'Confirm visually in VueOn (not established by this report)'
}

if ($Json) {
    $state | ConvertTo-Json -Depth 4
} else {
    [pscustomobject]$state | Format-List
}
