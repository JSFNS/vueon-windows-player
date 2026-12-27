# Read-only source contract and isolated companion monitor regression checks.
#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$collector = Join-Path $root 'Maintenance\Get-Status.ps1'
$monitor = Join-Path $root 'Tools\Test-PlayerHealth.ps1'
$expected = @(
    'Computer','Installed','InstalledVersion','PlayerAccountPresent','PlayerAccountEnabled',
    'AutoLoginEnabled','AutoLoginUser','AutoLoginDomain','StartupTaskPresent','StartupTaskState',
    'MaintenanceMode','PlayerProfileLoaded','ScreenSaverActive','SecureScreenSaver',
    'ScreenSaverTimeoutSeconds','MachineInactivityLimitSeconds','ViewerProcessCount',
    'EdgePairingProfileExists','WatchdogLogExists','LastBoot','LastUnexpectedShutdownEvent','PairingAndContent'
)
function Assert-Equal($Actual,$Expected,[string]$Context) {
    if ($Actual -cne $Expected) { throw ('{0}: expected {1}, got {2}' -f $Context,$Expected,$Actual) }
}
function Get-ScriptAst([string]$Path) {
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path,[ref]$tokens,[ref]$errors)
    if ($errors.Count -ne 0) { throw ('PowerShell parse error in ' + $Path) }
    return $ast
}
$ast = Get-ScriptAst $collector
Assert-Equal ($ast.ParamBlock.Parameters.Name.VariablePath.UserPath -join ',') 'Json' 'Released JSON switch'
$states = @($ast.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.HashtableAst] -and
        @($node.KeyValuePairs | Where-Object { $_.Item1.Value -ceq 'Computer' }).Count -eq 1
},$true))
Assert-Equal $states.Count 1 'Collector report hashtable'
$actual = @($states[0].KeyValuePairs | ForEach-Object { $_.Item1.Value })
Assert-Equal ($actual -join ',') ($expected -join ',') 'Exact released JSON key names and order'

foreach ($doc in @('README.md','START-HERE.md','docs\DEPLOYMENT.md')) {
    $body = Get-Content -LiteralPath (Join-Path $root $doc) -Raw
    if ($body -match '(?i)-AsJson\b|AutoLoginMatchesPlayer|ScheduledTaskState|LastTaskResult|WatchdogProcessDetected|ViewerProcessDetected|PlayerScreenSaverEnabled|PlayerScreenSaverSecure') {
        throw ('Unsupported health contract in ' + $doc)
    }
    if ($body -notmatch 'Get-Status\.ps1" -Json\b') { throw ('Missing correct JSON command in ' + $doc) }
}
$deployment = Get-Content -LiteralPath (Join-Path $root 'docs\DEPLOYMENT.md') -Raw
$documented = @([regex]::Matches($deployment,'(?m)^\| `([A-Za-z][A-Za-z0-9]*)` \|') | ForEach-Object { $_.Groups[1].Value })
Assert-Equal ($documented -join ',') ($expected -join ',') 'Documented field table matches implementation'

# Exact command allowlist is a guard against accidental remediation/network calls.
$monitorAst = Get-ScriptAst $monitor
$commands = $monitorAst.FindAll({param($node) $node -is [System.Management.Automation.Language.CommandAst]},$true)
$allowed = @('Set-StrictMode','Join-Path','Test-Path','ConvertFrom-Json','ConvertTo-Json','Test-True','Test-False','Test-NonemptyText','Write-Output')
foreach ($command in $commands) {
    $name = $command.GetCommandName()
    if ($null -eq $name) {
        Assert-Equal $command.Extent.Text '& $StatusScriptPath -Json' 'Only permitted dynamic call'
    } elseif ($name -notin $allowed) { throw ('Unexpected monitor command: ' + $name) }
}

# Real collector can run read-only on the clean Windows CI machine. The fixture
# tests below do not depend on the CI host having a VueOn account or task.
$real = ((& $collector -Json) -join [Environment]::NewLine) | ConvertFrom-Json
Assert-Equal ($real.PSObject.Properties.Name -join ',') ($expected -join ',') 'Actual collector JSON keys'
Assert-Equal ($real.MaintenanceMode -is [bool]) $true 'Actual maintenance boolean'
if ($real.PairingAndContent -notmatch 'not established') { throw 'Actual collector must disclaim playback.' }

$fixture = [ordered]@{
    Computer = 'TEST-PC'; Installed = $true; InstalledVersion = '1.0.0'
    PlayerAccountPresent = $true; PlayerAccountEnabled = $true
    AutoLoginEnabled = $true; AutoLoginUser = 'VueOnPlayer'; AutoLoginDomain = 'TEST-PC'
    StartupTaskPresent = $true; StartupTaskState = 'Running'; MaintenanceMode = $false
    PlayerProfileLoaded = $true; ScreenSaverActive = '0'; SecureScreenSaver = '0'
    ScreenSaverTimeoutSeconds = '0'; MachineInactivityLimitSeconds = ''
    ViewerProcessCount = 1; EdgePairingProfileExists = $true; WatchdogLogExists = $true
    LastBoot = '2026-12-22T10:00:00Z'; LastUnexpectedShutdownEvent = $null
    PairingAndContent = 'Confirm visually in VueOn (not established by this report)'
}
$temp = Join-Path ([IO.Path]::GetTempPath()) ('VueOnHealthTest-' + [guid]::NewGuid())
$null = New-Item -Path $temp -ItemType Directory
try {
    $stub = Join-Path $temp 'Get-Status.ps1'
    $reportFile = Join-Path $temp 'report.json'
    @'
[CmdletBinding()]
param([switch]$Json)
if (-not $Json) { throw 'Expected -Json' }
Get-Content -LiteralPath (Join-Path $PSScriptRoot 'report.json') -Raw
'@ | Set-Content -LiteralPath $stub -Encoding UTF8
    $ps = Join-Path $PSHOME 'powershell.exe'
    $script:passed = 0
    function Invoke-Case([string]$Name,[hashtable]$Change,[string]$Status,[int]$Code,[switch]$RequireAutoLogin,[string]$RawJson) {
        $data = [ordered]@{}
        foreach ($key in $fixture.Keys) { $data[$key] = $fixture[$key] }
        foreach ($key in $Change.Keys) { $data[$key] = $Change[$key] }
        if ($PSBoundParameters.ContainsKey('RawJson')) { $RawJson | Set-Content -LiteralPath $reportFile -Encoding UTF8 }
        else { $data | ConvertTo-Json | Set-Content -LiteralPath $reportFile -Encoding UTF8 }
        $args = @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$monitor,'-StatusScriptPath',$stub,'-Json')
        if ($RequireAutoLogin) { $args += '-ExpectAutoLogin' }
        $result = & $ps @args
        $exitCode = $LASTEXITCODE
        $output = ($result -join [Environment]::NewLine) | ConvertFrom-Json
        Assert-Equal $output.Status $Status $Name
        Assert-Equal $output.ExitCode $Code ($Name + ' JSON exit')
        Assert-Equal $exitCode $Code ($Name + ' process exit')
        Assert-Equal $output.PlaybackVerified $false ($Name + ' playback')
        Assert-Equal ($output.Readings.PSObject.Properties.Name -join ',') ($expected -join ',') ($Name + ' output readings')
        if ($Status -in @('Unknown','Maintenance','IndicatorsOK')) {
            Assert-Equal @($output.Failures).Count 0 ($Name + ' no false failure')
        }
        if ($Status -eq 'Unknown') {
            if (@($output.Unknowns).Count -eq 0) { throw ($Name + ' missing unknown reason') }
        }
        $script:passed++
        Write-Host ('PASS ' + $Name)
    }
    Invoke-Case 'baseline v1.0.0 indicators only' @{} IndicatorsOK 0
    Invoke-Case 'v1.0.1 compatible indicators' @{InstalledVersion='1.0.1'} IndicatorsOK 0
    Invoke-Case 'unsupported installed version' @{InstalledVersion='9.9.9'} Unknown 2
    Invoke-Case 'manual login supported' @{AutoLoginEnabled=$false;AutoLoginUser='';AutoLoginDomain=''} IndicatorsOK 0
    Invoke-Case 'explicit autologon requirement' @{AutoLoginEnabled=$false} Attention 1 -RequireAutoLogin
    Invoke-Case 'wrong configured user' @{AutoLoginUser='OtherUser'} Attention 1
    Invoke-Case 'disabled task' @{StartupTaskState='Disabled'} Attention 1
    Invoke-Case 'disabled player account' @{PlayerAccountEnabled=$false} Attention 1
    Invoke-Case 'active secure screensaver' @{ScreenSaverActive='1';SecureScreenSaver='1';ScreenSaverTimeoutSeconds='300'} Attention 1
    Invoke-Case 'maintenance suppresses failures and unknowns' @{MaintenanceMode=$true;StartupTaskState='Disabled';ViewerProcessCount=0;PlayerAccountEnabled=$false} Maintenance 0
    Invoke-Case 'unloaded hive' @{PlayerProfileLoaded=$false;ScreenSaverActive='Not checked (player profile unavailable)';SecureScreenSaver='Unknown';ScreenSaverTimeoutSeconds='Unknown'} Unknown 2
    Invoke-Case 'blank desktop values' @{ScreenSaverActive='';SecureScreenSaver='';ScreenSaverTimeoutSeconds=''} Unknown 2
    Invoke-Case 'malformed screensaver setting' @{ScreenSaverActive=1} Unknown 2
    Invoke-Case 'zero viewer count' @{ViewerProcessCount=0} Unknown 2
    Invoke-Case 'unknown viewer count' @{ViewerProcessCount=$null} Unknown 2
    Invoke-Case 'malformed viewer count' @{ViewerProcessCount='1'} Unknown 2
    Invoke-Case 'missing account is not disabled' @{PlayerAccountPresent=$false;PlayerAccountEnabled=$false} Unknown 2
    Invoke-Case 'missing task' @{StartupTaskPresent=$false;StartupTaskState='Missing'} Unknown 2
    Invoke-Case 'pairing directory not observed' @{EdgePairingProfileExists=$false} Unknown 2
    Invoke-Case 'watchdog log not observed' @{WatchdogLogExists=$false} Unknown 2
    Invoke-Case 'unreadable deployment version' @{InstalledVersion='Unreadable'} Unknown 2
    Invoke-Case 'missing maintenance state' @{MaintenanceMode=$null;StartupTaskState='Disabled'} Unknown 2
    Invoke-Case 'malformed maintenance state' @{MaintenanceMode='false'} Unknown 2
    Invoke-Case 'confirmed failure takes precedence over unknown' @{StartupTaskState='Disabled';ViewerProcessCount=0} Attention 1
    Invoke-Case 'historical shutdown and policy advisory' @{LastUnexpectedShutdownEvent='2026-12-22T11:00:00Z';MachineInactivityLimitSeconds='300'} IndicatorsOK 0
    Invoke-Case 'partial report' @{} Unknown 2 -RawJson '{"MaintenanceMode":false}'
    Invoke-Case 'partial maintenance report' @{} Maintenance 0 -RawJson '{"MaintenanceMode":true}'
    Invoke-Case 'invalid JSON' @{} Unknown 2 -RawJson 'not json'
    $fixture | ConvertTo-Json | Set-Content -LiteralPath $reportFile -Encoding UTF8
    $text = & $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $monitor -StatusScriptPath $stub
    Assert-Equal $LASTEXITCODE 0 'Human-readable exit'
    if (($text -join ' ') -notmatch 'IndicatorsOK.*playback unverified') { throw 'Human-readable playback disclaimer missing.' }
    $script:passed++
    "throw 'Fixture collector error'" | Set-Content -LiteralPath $stub -Encoding UTF8
    $output = & $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $monitor -StatusScriptPath $stub -Json
    Assert-Equal $LASTEXITCODE 2 'Collector exception exit'
    Assert-Equal (($output -join [Environment]::NewLine | ConvertFrom-Json).Status) 'Unknown' 'Collector exception status'
    $script:passed++
    Remove-Item -LiteralPath $stub
    $output = & $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $monitor -StatusScriptPath $stub -Json
    Assert-Equal $LASTEXITCODE 2 'Missing collector exit'
    Assert-Equal (($output -join [Environment]::NewLine | ConvertFrom-Json).Status) 'Unknown' 'Missing collector status'
    $script:passed++
    Write-Host ('Passed {0} standalone monitor cases plus source, docs and live collector contract checks.' -f $script:passed)
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force
}

# All assertions passed. Do not leak an expected negative child-process exit code
# into the parent Windows CI step. Throws above still fail the test.
exit 0
