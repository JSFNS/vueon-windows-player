# Release contracts: source version, package contents, health and safety gates.
# Runs on a clean Windows build machine with no installed VueOn account.
#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+ { throw ('Unexpected stable version: ' + $version) }
$installer = Get-Content -LiteralPath (Join-Path $root 'Install-VueOn.ps1') -Raw
if ($installer -notmatch [regex]::Escape(('$script:version = ''' + $version + ''''))) {
    throw 'Installer and VERSION do not match.'
}
if ($installer -match '0\.1\.8-preview|unsigned preview|Planned for installer v1\.0') {
    throw 'Installer still contains preview-only release wording.'
}
if (-not (Test-Path -LiteralPath (Join-Path $root 'RELEASE-NOTES.md'))) {
    throw 'Release notes missing.'
}
foreach ($path in @(
    'Install-VueOn.cmd',
    'Install-VueOn.ps1',
    'Runtime\Start-VueOn.ps1',
    'Modules\VueOn.Desktop.psm1',
    'Modules\VueOn.AutoSetup.psm1',
    'Maintenance\Repair-PlayerScreenSaver.ps1',
    'Maintenance\Get-Status.ps1',
    'Tools\Test-PlayerHealth.ps1',
    'Tests\Test-HealthContract.ps1',
    'Branding\VueOn-Wallpaper.png',
    'Branding\VueOn-LockScreen.png',
    'Branding\VueOn-Account.png',
    'START-HERE.md',
    'docs\DEPLOYMENT.md'
)) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $path) -PathType Leaf)) {
        throw ('Required release file absent: ' + $path)
    }
}
$health = Get-Content -LiteralPath (Join-Path $root 'Maintenance\Get-Status.ps1') -Raw
if ($health -notmatch 'AutoLoginEnabled' -or
    $health -notmatch 'ScreenSaverActive' -or
    $health -notmatch 'ViewerProcessCount' -or
    $health -notmatch 'StartupTaskPresent' -or
    $health -notmatch 'Json') {
    throw 'Read-only health checks and JSON mode must be present.'
}
if ($health -match 'Set-ItemProperty|New-LocalUser|Remove-LocalUser|Stop-Process|Restart-Computer') {
    throw 'Health report must never change Windows configuration.'
}
$watchdog = Get-Content -LiteralPath (Join-Path $root 'Runtime\Start-VueOn.ps1') -Raw
if ($watchdog -notmatch 'Set-VueOnPlayerScreenSaverOff' -or
    $watchdog -notmatch 'Test-VueOnBrowserRunning' -or
    $watchdog -match '--inprivate|--guest|Remove-Item.*EdgeProfile') {
    throw 'Player screensaver/Edge pairing checks failed.'
}
Write-Host ('Full release source contracts passed for v' + $version)

& (Join-Path $PSScriptRoot 'Test-UpdateContract.ps1')
& (Join-Path $PSScriptRoot 'Test-HealthContract.ps1')
) { throw ('Unexpected stable version: ' + $version) }
$installer = Get-Content -LiteralPath (Join-Path $root 'Install-VueOn.ps1') -Raw
if ($installer -notmatch [regex]::Escape('$script:version = ''1.0.1''')) {
    throw 'Installer and VERSION do not match the 1.0.1 release.'
}
if ($installer -match '0\.1\.8-preview|unsigned preview|Planned for installer v1\.0') {
    throw 'Installer still contains preview-only release wording.'
}
if (-not (Test-Path -LiteralPath (Join-Path $root 'RELEASE-NOTES.md'))) {
    throw 'Release notes missing.'
}
foreach ($path in @(
    'Install-VueOn.cmd',
    'Install-VueOn.ps1',
    'Runtime\Start-VueOn.ps1',
    'Modules\VueOn.Desktop.psm1',
    'Modules\VueOn.AutoSetup.psm1',
    'Maintenance\Repair-PlayerScreenSaver.ps1',
    'Maintenance\Get-Status.ps1',
    'Tools\Test-PlayerHealth.ps1',
    'Tests\Test-HealthContract.ps1',
    'Branding\VueOn-Wallpaper.png',
    'Branding\VueOn-LockScreen.png',
    'Branding\VueOn-Account.png',
    'START-HERE.md',
    'docs\DEPLOYMENT.md'
)) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $path) -PathType Leaf)) {
        throw ('Required release file absent: ' + $path)
    }
}
$health = Get-Content -LiteralPath (Join-Path $root 'Maintenance\Get-Status.ps1') -Raw
if ($health -notmatch 'AutoLoginEnabled' -or
    $health -notmatch 'ScreenSaverActive' -or
    $health -notmatch 'ViewerProcessCount' -or
    $health -notmatch 'StartupTaskPresent' -or
    $health -notmatch 'Json') {
    throw 'Read-only health checks and JSON mode must be present.'
}
if ($health -match 'Set-ItemProperty|New-LocalUser|Remove-LocalUser|Stop-Process|Restart-Computer') {
    throw 'Health report must never change Windows configuration.'
}
$watchdog = Get-Content -LiteralPath (Join-Path $root 'Runtime\Start-VueOn.ps1') -Raw
if ($watchdog -notmatch 'Set-VueOnPlayerScreenSaverOff' -or
    $watchdog -notmatch 'Test-VueOnBrowserRunning' -or
    $watchdog -match '--inprivate|--guest|Remove-Item.*EdgeProfile') {
    throw 'Player screensaver/Edge pairing checks failed.'
}
Write-Host ('Full release source contracts passed for v' + $version)

& (Join-Path $PSScriptRoot 'Test-HealthContract.ps1')
