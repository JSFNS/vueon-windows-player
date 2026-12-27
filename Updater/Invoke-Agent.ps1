#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'VueOn.Update.psm1') -Force
Assert-VueOnProtectedPath $PSScriptRoot
$endpoint='https://ygpemzlyrjnnlnirhggx.supabase.co/rest/v1/rpc/'
$anon='eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InlncGVtemx5cmpubmxuaXJoZ2d4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzY2OTU2MzYsImV4cCI6MjA5MjI3MTYzNn0.BdN4dmiBChJE4cqqmwW-2NWGlrg9q17qkx-CkCyc-Bg'
$enrollment=Join-Path $PSScriptRoot 'enrollment.bin'
$invoke=Join-Path $PSScriptRoot 'Invoke-Update.ps1'
$stateFile=Join-Path $PSScriptRoot 'status.json'
$config=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'config.json') -Raw | ConvertFrom-Json
$ps=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
# A pending transaction is recovered before any network dependency.
if(Test-Path -LiteralPath (Join-Path $PSScriptRoot 'transaction.json')){
    & $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $invoke
    exit $LASTEXITCODE
}
if(-not (Test-Path -LiteralPath $enrollment)){
    & $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $invoke
    exit $LASTEXITCODE
}
Add-Type -AssemblyName System.Security
$token=[Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($enrollment),$null,[Security.Cryptography.DataProtectionScope]::LocalMachine))
function Call-Portal([string]$Name,[hashtable]$Body){
    $Body._token=$token
    Invoke-RestMethod -Method Post -Uri ($endpoint+$Name) -Headers @{apikey=$anon;Authorization="Bearer $anon"} -ContentType 'application/json' -Body ($Body|ConvertTo-Json -Compress) -TimeoutSec 20
}
try {
    $report=Get-Content -LiteralPath (Join-Path $env:ProgramData 'VueOnPlayer\deployment-report.json') -Raw|ConvertFrom-Json
    $installed=[string]$report.Version
    $null=ConvertTo-VueOnVersion $installed
    $state=if(Test-Path -LiteralPath $stateFile){Get-Content -LiteralPath $stateFile -Raw|ConvertFrom-Json}else{$null}
    $lastWeek=if($state){[string]$state.last_week}else{''}
    # Control-plane polling does not contact GitHub or update the screen heartbeat.
    $policy=Call-Portal 'wu_poll' @{_version=$installed;_status=if($state){[string]$state.status}else{'idle'}}
    if(-not $policy){exit 0}
    $cmd=$policy.command
    $weekly=$policy.automatic -eq $true -and (Test-VueOnWeeklyWindow (Get-Date) $config.minute $lastWeek)
    if($cmd -or ($weekly -and $policy.target_version)){
        if(Test-Path -LiteralPath (Join-Path $env:ProgramData 'VueOnPlayer\maintenance.flag')){exit 0}
        $version=if($cmd){[string]$cmd.version}else{[string]$policy.target_version}
        $null=ConvertTo-VueOnVersion $version
        $pending=Join-Path $PSScriptRoot 'pending-result.json'
        if($cmd -and (Test-Path -LiteralPath $pending)){
            $old=Get-Content -LiteralPath $pending -Raw|ConvertFrom-Json
            if($old.command_id -eq $cmd.id){
                if(-not (Call-Portal 'wu_ack' @{_command_id=$old.command_id;_status=$old.status;_version=$old.version})){throw 'Acknowledgement not accepted'}
                Remove-Item -LiteralPath $pending -Force;exit 0
            }
            Remove-Item -LiteralPath $pending -Force
        }
        # Weekly managed checks use explicit target, not GitHub latest.
        if($weekly -and -not $cmd){
            Write-VueOnAtomicFile $stateFile ([ordered]@{status='checking';version=$installed;last_week=(Get-Date).ToString('yyyy-MM-dd');at=[datetime]::UtcNow.ToString('o');playback_verified=$false}|ConvertTo-Json -Compress)
        }
        # The command can only request a signed increasing version. No executable,
        # arbitrary URL, shell argument or credential may come from the portal.
        & $ps -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $invoke -Manual -TargetVersion $version
        $nativeExit=$LASTEXITCODE
        $result=Get-Content -LiteralPath $stateFile -Raw|ConvertFrom-Json
        if($cmd -and $result.status -ne 'maintenance_deferred'){
            $status=if($result.status -in @('installed_indicators_only','up_to_date','rolled_back')){[string]$result.status}else{'failed'}
            if($nativeExit -ne 0 -and $status -ne 'rolled_back'){$status='failed'}
            $payload=@{command_id=[string]$cmd.id;status=$status;version=[string]$result.version}
            Write-VueOnAtomicFile $pending ($payload|ConvertTo-Json -Compress)
            if(-not (Call-Portal 'wu_ack' @{_command_id=$payload.command_id;_status=$payload.status;_version=$payload.version})){throw 'Acknowledgement not accepted'}
            Remove-Item -LiteralPath $pending -Force
        }
    }
}catch{Write-Warning 'VueOn native updater control-plane unavailable; no unverified update attempted.';exit 1}
