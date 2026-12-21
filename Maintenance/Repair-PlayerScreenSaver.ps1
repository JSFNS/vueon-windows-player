# Run as SYSTEM or administrator to fix ONLY the dedicated VueOnPlayer profile.
# Does not modify machine-wide locking, Windows updates, Defender, or other users.
#Requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
try {
    $account=Get-LocalUser -Name 'VueOnPlayer' -ErrorAction Stop
    $sid=$account.SID.Value
    $hive="Registry::HKEY_USERS\$sid"
    if (-not (Test-Path -LiteralPath $hive)) {
        throw 'VueOnPlayer registry hive is not loaded. Sign in as VueOnPlayer, then retry from SYSTEM. No changes made.'
    }
    $desktop=Join-Path $hive 'Control Panel\Desktop'
    $userPolicy=Join-Path $hive 'Software\Policies\Microsoft\Windows\Control Panel\Desktop'
    if (Test-Path -LiteralPath $userPolicy) {
        $p=Get-ItemProperty -LiteralPath $userPolicy
        if (($p.PSObject.Properties['ScreenSaveActive'] -and [string]$p.ScreenSaveActive -eq '1') -or
            ($p.PSObject.Properties['ScreenSaverIsSecure'] -and [string]$p.ScreenSaverIsSecure -eq '1')) {
            throw 'A user Group Policy enforces screensaver or password protection. Resolve the managing policy; nothing was bypassed.'
        }
    }
    $machinePolicy='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
    if (Test-Path -LiteralPath $machinePolicy) {
        $m=Get-ItemProperty -LiteralPath $machinePolicy
        if ($m.PSObject.Properties['InactivityTimeoutSecs'] -and
            [int]$m.InactivityTimeoutSecs -gt 0) {
            Write-Warning ('Machine inactivity limit is '+$m.InactivityTimeoutSecs+'s. This repair does not change machine-wide security.')
        }
    }

    foreach ($value in @('ScreenSaveActive','ScreenSaverIsSecure','ScreenSaveTimeOut')) {
        New-ItemProperty -LiteralPath $desktop -Name $value -Value '0' -PropertyType String -Force -ErrorAction Stop | Out-Null
    }
    $v=Get-ItemProperty -LiteralPath $desktop -ErrorAction Stop
    if ([string]$v.ScreenSaveActive -ne '0' -or
        [string]$v.ScreenSaverIsSecure -ne '0' -or
        [string]$v.ScreenSaveTimeOut -ne '0') {
        throw 'The VueOnPlayer-only screensaver settings could not be verified.'
    }
    Write-Host 'SUCCESS: VueOnPlayer 5-minute password-protected screensaver disabled.' -ForegroundColor Green
    Write-Host 'No changes to administrator accounts or machine-wide inactivity policies.'
    Write-Host 'Sign out of VueOnPlayer and sign back in (or restart) to ensure the interactive session uses the updated settings.'
} catch {
    Write-Error ('VueOnPlayer screensaver repair stopped: '+$_.Exception.Message)
    exit 1
}
