#Requires -Version 5.1
[CmdletBinding()]
param([switch]$Manual,[string]$TargetVersion)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'VueOn.Update.psm1') -Force
$root=Join-Path $env:ProgramData 'VueOnPlayer'
$report=Join-Path $root 'deployment-report.json'
$flag=Join-Path $root 'maintenance.flag'
$journal=Join-Path $PSScriptRoot 'transaction.json'
$backup=Join-Path $PSScriptRoot 'backup'
$statePath=Join-Path $PSScriptRoot 'status.json'
$configPath=Join-Path $PSScriptRoot 'config.json'
$keyPath=Join-Path $PSScriptRoot 'release-public.xml'
$taskName='VueOnPlayer-Start'
function Set-UpdateStatus([string]$Status,[string]$Version,[string]$LastWeek) {
    Write-VueOnAtomicFile $statePath ([ordered]@{status=$Status;version=$Version;last_week=$LastWeek;at=[datetime]::UtcNow.ToString('o');playback_verified=$false}|ConvertTo-Json -Compress)
}
function Restore-Transaction {
    $j=Get-Content -LiteralPath $journal -Raw|ConvertFrom-Json
    if ($j.marker -notmatch '^vueon-update:[a-f0-9]{32}$') { throw 'Invalid recovery journal' }
    if([string](Get-ScheduledTask -TaskName $taskName).State -eq 'Running'){Stop-ScheduledTask -TaskName $taskName}
    foreach($name in @(Get-VueOnManagedPaths)+@('deployment-report.json')){
        $target=Join-Path $root $name
        Assert-VueOnProtectedPath $target
        Copy-VueOnAtomicFile (Join-Path $backup $name) $target
    }
    if ((Test-Path -LiteralPath $flag -PathType Leaf) -and [IO.File]::ReadAllText($flag) -ceq $j.marker) { Remove-Item -LiteralPath $flag -Force }
    if ($j.was_running -and -not (Test-Path -LiteralPath $flag)) { Start-ScheduledTask -TaskName $taskName }
    Remove-Item -LiteralPath $journal -Force
    Set-UpdateStatus 'rolled_back' $j.previous_version $j.last_week
}
function Read-CurrentVersion { (Get-Content -LiteralPath $report -Raw|ConvertFrom-Json).Version }
# A SYSTEM task is never registered until an administrator installs the private updater.
$lockFile=Join-Path $PSScriptRoot 'update.lock'
Assert-VueOnProtectedPath $PSScriptRoot
$lock=$null
$lastWeek=''
try {
    try {$lock=[IO.File]::Open($lockFile,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)} catch {exit 0}
    Assert-VueOnProtectedPath $root
    foreach($dir in @('Runtime','Modules','Maintenance')) { Assert-VueOnProtectedPath (Join-Path $root $dir) }
    Assert-VueOnProtectedPath $report
    if (Test-Path -LiteralPath $journal) { Restore-Transaction;exit 0 }
    $installed=Read-CurrentVersion
    $null=ConvertTo-VueOnVersion $installed
    $config=Get-Content -LiteralPath $configPath -Raw|ConvertFrom-Json
    $lastWeek=''
    if(Test-Path -LiteralPath $statePath){$lastWeek=[string](Get-Content -LiteralPath $statePath -Raw|ConvertFrom-Json).last_week}
    if(-not (Test-Path -LiteralPath $keyPath -PathType Leaf)) { Set-UpdateStatus 'signing_key_required' $installed $lastWeek;exit 0 }
    # Portal agent supplies only a version; all assets originate at the fixed release origin.
    $due=$Manual -or ($config.automatic -eq $true -and (Test-VueOnWeeklyWindow (Get-Date) $config.minute $lastWeek))
    if(-not $due){exit 0}
    if(Test-Path -LiteralPath $flag){Set-UpdateStatus 'maintenance_deferred' $installed $lastWeek;exit 0}
    if(-not $Manual){$lastWeek=(Get-Date).ToString('yyyy-MM-dd');Set-UpdateStatus 'checking' $installed $lastWeek}
    $stage=Join-Path $PSScriptRoot ('stage-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $stage
    try {
        if(-not $TargetVersion){
            # Only one GitHub latest-version lookup in a permitted weekly window.
            $latest=Invoke-RestMethod -Uri 'https://api.github.com/repos/JSFNS/vueon-windows-player/releases/latest' -TimeoutSec 30 -Headers @{'User-Agent'='VueOnWindowsUpdater'}
            if($latest.draft -or $latest.prerelease -or $latest.tag_name -notmatch '^v([0-9]+\.[0-9]+\.[0-9]+)$'){throw 'No stable release'}
            $TargetVersion=$latest.tag_name.Substring(1)
        }
        $target=ConvertTo-VueOnVersion $TargetVersion
        if($target -le (ConvertTo-VueOnVersion $installed)){Set-UpdateStatus 'up_to_date' $installed $lastWeek;exit 0}
        $base="https://github.com/JSFNS/vueon-windows-player/releases/download/v$TargetVersion"
        $manifest=Join-Path $stage 'manifest.json';$sig=Join-Path $stage 'manifest.sig';$archive=Join-Path $stage 'package.zip'
        Get-VueOnAsset "$base/update-manifest.json" $manifest 16384
        Get-VueOnAsset "$base/update-manifest.sig" $sig 8192
        $signed=Read-VueOnSignedManifest $manifest $sig $keyPath $TargetVersion $installed
        Get-VueOnAsset "$base/$($signed.archive)" $archive $signed.size
        $payload=Join-Path $stage 'payload'
        Expand-VueOnVerifiedPayload $archive $signed $payload
        $task=Get-ScheduledTask -TaskName $taskName
        if([string]$task.State -notin @('Running','Ready')){throw 'Startup task is not ready'}
        foreach($name in @(Get-VueOnManagedPaths)+@('deployment-report.json')){Assert-VueOnProtectedPath (Join-Path $root $name)}
        if(Test-Path -LiteralPath $flag){Set-UpdateStatus 'maintenance_deferred' $installed $lastWeek;exit 0}
        if(Test-Path -LiteralPath $backup){Remove-Item -LiteralPath $backup -Recurse -Force}
        $null=New-Item -ItemType Directory -Path $backup
        foreach($name in @(Get-VueOnManagedPaths)+@('deployment-report.json')){
            $dest=Join-Path $backup $name;$null=New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force
            [IO.File]::Copy((Join-Path $root $name),$dest,$false)
        }
        $marker='vueon-update:'+([guid]::NewGuid().ToString('N'))
        # Journal exists before any write or task stop, including a power loss.
        $tx=[ordered]@{marker=$marker;previous_version=$installed;was_running=([string]$task.State -eq 'Running');last_week=$lastWeek}
        Write-VueOnAtomicFile $journal ($tx|ConvertTo-Json -Compress)
        $markerTemp=$flag+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
        try{
            [IO.File]::WriteAllText($markerTemp,$marker,[Text.Encoding]::ASCII)
            [IO.File]::Move($markerTemp,$flag)
        }catch{
            Remove-Item -LiteralPath $journal -Force
            throw
        }finally{if([IO.File]::Exists($markerTemp)){[IO.File]::Delete($markerTemp)}}
        try {
            if($tx.was_running){Stop-ScheduledTask -TaskName $taskName}
            foreach($name in Get-VueOnManagedPaths){Copy-VueOnAtomicFile (Join-Path $payload $name) (Join-Path $root $name)}
            $original=Get-Content -LiteralPath $report -Raw|ConvertFrom-Json
            $original.Version=$TargetVersion
            Write-VueOnAtomicFile $report ($original|ConvertTo-Json -Depth 8)
            # Success means deployed files and task configuration, not content rendering.
            if((Read-CurrentVersion) -cne $TargetVersion){throw 'Version report failed validation'}
            if([IO.File]::ReadAllText($flag) -ceq $marker){Remove-Item -LiteralPath $flag -Force}else{throw 'Maintenance flag changed'}
            if($tx.was_running){Start-ScheduledTask -TaskName $taskName;Start-Sleep -Seconds 2;if([string](Get-ScheduledTask -TaskName $taskName).State -ne 'Running'){throw 'Watchdog task did not restart'}}
            Remove-Item -LiteralPath $journal -Force
            Set-UpdateStatus 'installed_indicators_only' $TargetVersion $lastWeek
        }catch{Restore-Transaction;throw}
    }finally{if(Test-Path -LiteralPath $stage){Remove-Item -LiteralPath $stage -Recurse -Force}}
}catch{
    # Never print RPC credentials, arbitrary server detail or manifest bytes into logs.
    if(-not (Test-Path -LiteralPath $journal) -and -not ((Test-Path -LiteralPath $statePath) -and (Get-Content -LiteralPath $statePath -Raw|ConvertFrom-Json).status -eq 'rolled_back')){
        try{Set-UpdateStatus 'failed' (Read-CurrentVersion) $lastWeek}catch{}
    }
    Write-Error 'VueOn update deferred or failed; check protected updater status and recovery journal.'
    exit 1
}finally{if($lock){$lock.Dispose()}}
