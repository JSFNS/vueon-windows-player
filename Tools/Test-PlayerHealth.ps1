# Standalone, read-only consumer of the unchanged VueOn v1.0.0/v1.0.1 health report.
#Requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$Json,
    [switch]$ExpectAutoLogin,
    # Use only a trusted copy of Get-Status.ps1. Defaults to the installed collector.
    [string]$StatusScriptPath = (Join-Path $env:ProgramData 'VueOnPlayer\Maintenance\Get-Status.ps1')
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$fields = @(
    'Computer','Installed','InstalledVersion','PlayerAccountPresent','PlayerAccountEnabled',
    'AutoLoginEnabled','AutoLoginUser','AutoLoginDomain','StartupTaskPresent','StartupTaskState',
    'MaintenanceMode','PlayerProfileLoaded','ScreenSaverActive','SecureScreenSaver',
    'ScreenSaverTimeoutSeconds','MachineInactivityLimitSeconds','ViewerProcessCount',
    'EdgePairingProfileExists','WatchdogLogExists','LastBoot','LastUnexpectedShutdownEvent','PairingAndContent'
)
$failures = [System.Collections.Generic.List[string]]::new()
$unknowns = [System.Collections.Generic.List[string]]::new()
$advisories = [System.Collections.Generic.List[string]]::new()
$readings = [ordered]@{}
foreach ($field in $fields) { $readings[$field] = $null }
$collected = $false
try {
    if (-not (Test-Path -LiteralPath $StatusScriptPath -PathType Leaf)) {
        throw 'Installed collector not found.'
    }
    # The released collector accepts -Json, NOT -AsJson. Do not invoke repairs.
    $raw = & $StatusScriptPath -Json
    $report = ($raw -join [Environment]::NewLine) | ConvertFrom-Json -ErrorAction Stop
    if ($null -eq $report -or $report -isnot [pscustomobject]) { throw 'Expected a JSON object.' }
    foreach ($field in $fields) {
        $property = $report.PSObject.Properties[$field]
        if ($null -ne $property) { $readings[$field] = $property.Value }
    }
    $collected = $true
} catch {
    # Do not echo arbitrary collector error text or raw JSON into monitoring output.
    $unknowns.Add('Collector missing, failed or returned invalid JSON; inspect Get-Status.ps1 locally.')
}
function Test-True($Value) { return ($Value -is [bool] -and $Value) }
function Test-False($Value) { return ($Value -is [bool] -and -not $Value) }
function Test-NonemptyText($Value) {
    return ($Value -is [string] -and -not [string]::IsNullOrWhiteSpace($Value) -and
        $Value -notin @('Unknown','Unavailable','Unreadable','Missing'))
}

$status = 'Unknown'
$code = 2
if ($collected -and (Test-True $readings.MaintenanceMode)) {
    $status = 'Maintenance'
    $code = 0
    $advisories.Add('Maintenance flag is present; health alerts suppressed. No state changed.')
} elseif ($collected -and (Test-False $readings.MaintenanceMode)) {
    if (-not (Test-True $readings.Installed)) { $unknowns.Add('Deployment report not confirmed present.') }
    if (-not (Test-NonemptyText $readings.InstalledVersion)) { $unknowns.Add('Installed version unavailable.') }
    elseif ($readings.InstalledVersion -notin @('1.0.0','1.0.1')) { $unknowns.Add('Collector contract has only been validated with v1.0.0 and v1.0.1.') }

    if (Test-True $readings.PlayerAccountPresent) {
        if (Test-False $readings.PlayerAccountEnabled) { $failures.Add('VueOnPlayer account is disabled.') }
        elseif (-not (Test-True $readings.PlayerAccountEnabled)) { $unknowns.Add('Player account enabled state unavailable.') }
    } else { $unknowns.Add('Player account not observed; absence and lookup failure are indistinguishable in v1.0.0.') }

    if (Test-True $readings.StartupTaskPresent) {
        if ($readings.StartupTaskState -ceq 'Disabled') { $failures.Add('VueOnPlayer-Start scheduled task is disabled.') }
        elseif ($readings.StartupTaskState -notin @('Ready','Running')) { $unknowns.Add('Startup task state is not Ready or Running.') }
        elseif ($readings.StartupTaskState -eq 'Ready') { $advisories.Add('Startup task Ready is not proof the watchdog is running.') }
    } else { $unknowns.Add('Startup task not observed; absence and lookup failure are indistinguishable in v1.0.0.') }

    if (Test-True $readings.AutoLoginEnabled) {
        if (-not (Test-NonemptyText $readings.AutoLoginUser)) { $unknowns.Add('Configured autologon username unavailable.') }
        elseif ($readings.AutoLoginUser -ine 'VueOnPlayer') { $failures.Add('Autologon is configured for a different account.') }
        if (-not (Test-NonemptyText $readings.AutoLoginDomain) -or -not (Test-NonemptyText $readings.Computer)) {
            $unknowns.Add('Configured autologon domain or computer name unavailable.')
        } elseif ($readings.AutoLoginDomain -ine $readings.Computer -and $readings.AutoLoginDomain -ne '.') {
            $advisories.Add('Autologon domain does not match this computer; verify local account configuration.')
        }
        $advisories.Add('Configured autologon does not verify a stored password or successful sign-in.')
    } elseif (Test-False $readings.AutoLoginEnabled) {
        if ($ExpectAutoLogin) { $failures.Add('Autologon flag is not enabled but this device expects it.') }
        else { $advisories.Add('Autologon is optional and is not enabled.') }
    } else { $unknowns.Add('Autologon flag unavailable.') }

    if (Test-True $readings.PlayerProfileLoaded) {
        if ($readings.ScreenSaverActive -is [string] -and $readings.ScreenSaverActive -ceq '1') { $failures.Add('Player screensaver is enabled.') }
        elseif ($readings.ScreenSaverActive -isnot [string] -or $readings.ScreenSaverActive -cne '0') { $unknowns.Add('Player screensaver active setting unavailable.') }
        if ($readings.SecureScreenSaver -isnot [string] -or $readings.SecureScreenSaver -cnotin @('0','1')) { $unknowns.Add('Secure screensaver setting unavailable.') }
        elseif ($readings.SecureScreenSaver -ceq '1') { $advisories.Add('Player secure screensaver is configured; verify lock behaviour.') }
        $timeout = 0
        if ($readings.ScreenSaverTimeoutSeconds -isnot [string] -or
            -not [int]::TryParse($readings.ScreenSaverTimeoutSeconds,[ref]$timeout) -or $timeout -lt 0) {
            $unknowns.Add('Player screensaver timeout unavailable.')
        }
    } else { $unknowns.Add('Player profile is not confirmed loaded; screensaver readings are not authoritative.') }

    $count = $readings.ViewerProcessCount
    if (($count -is [int] -or $count -is [long]) -and $count -gt 0) {
        $advisories.Add('Matching Edge command line(s) observed; rendering, pairing and playback remain unverified.')
    } else { $unknowns.Add('No positive viewer process evidence; zero may mean no match or an unavailable query/command line.') }
    if (-not (Test-True $readings.EdgePairingProfileExists)) { $unknowns.Add('Edge profile directory not confirmed; this is not a pairing test.') }
    if (-not (Test-True $readings.WatchdogLogExists)) { $unknowns.Add('Watchdog log file not confirmed; this is not a watchdog liveness test.') }
    if ($null -eq $readings.LastBoot -or [string]::IsNullOrWhiteSpace([string]$readings.LastBoot)) {
        $unknowns.Add('Last boot time unavailable.')
    }
    $limit = 0
    if ($readings.MachineInactivityLimitSeconds -is [string] -and
        [int]::TryParse($readings.MachineInactivityLimitSeconds,[ref]$limit) -and $limit -ge 0) {
        if ($limit -gt 0) { $advisories.Add('Machine-wide inactivity limit is configured; investigate policy separately.') }
    } else { $advisories.Add('Machine inactivity limit not reported; absent and unreadable are indistinguishable.') }
    if ($null -ne $readings.LastUnexpectedShutdownEvent) {
        $advisories.Add('An unexpected-shutdown event was reported in the last 14 days; investigate separately.')
    } else { $advisories.Add('No unexpected-shutdown event reported; absence and query failure are indistinguishable.') }

    if ($failures.Count -gt 0) { $status = 'Attention'; $code = 1 }
    elseif ($unknowns.Count -eq 0) { $status = 'IndicatorsOK'; $code = 0 }
} elseif ($collected) {
    $unknowns.Add('Maintenance state missing or invalid; health evaluation withheld.')
}
$advisories.Add('Pairing and visible content must be verified in VueOn and on the physical display.')
$result = [pscustomobject][ordered]@{
    Status = $status
    ExitCode = $code
    PlaybackVerified = $false
    Failures = @($failures.ToArray())
    Unknowns = @($unknowns.ToArray())
    Advisories = @($advisories.ToArray())
    Readings = [pscustomobject]$readings
}
if ($Json) { $result | ConvertTo-Json -Depth 5 }
else {
    Write-Output ('VueOn local health: {0} (exit {1}); playback unverified.' -f $status,$code)
    foreach ($item in $failures) { Write-Output ('ATTENTION: ' + $item) }
    foreach ($item in $unknowns) { Write-Output ('UNKNOWN: ' + $item) }
    foreach ($item in $advisories) { Write-Output ('NOTE: ' + $item) }
}
exit $code
