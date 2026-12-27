#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ReleasePublicKey,[switch]$DisableWeekly)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$identity=[Security.Principal.WindowsIdentity]::GetCurrent()
if(-not ([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Run as administrator'}
$root=Join-Path $env:ProgramFiles 'VueOnUpdater'
$player=Join-Path $env:ProgramData 'VueOnPlayer'
if(-not (Test-Path -LiteralPath (Join-Path $player 'deployment-report.json') -PathType Leaf)){throw 'Existing VueOn installation required'}
if(Test-Path -LiteralPath $root){throw 'Updater already provisioned; no silent trust-key replacement'}
# Create the root with explicit privileged access from the outset.
$security=New-Object Security.AccessControl.DirectorySecurity
$security.SetAccessRuleProtection($true,$false)
$admin=[Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
$system=[Security.Principal.SecurityIdentifier]::new('S-1-5-18')
$security.SetOwner($admin)
foreach($sid in @($admin,$system)){
    $rule=[Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
    $security.AddAccessRule($rule)
}
$null=[IO.Directory]::CreateDirectory($root,$security)
Import-Module (Join-Path $PSScriptRoot 'VueOn.Update.psm1') -Force
Assert-VueOnProtectedPath $root
# Validate the operator-supplied public half before installing it.
$key=[IO.File]::ReadAllText((Resolve-Path -LiteralPath $ReleasePublicKey).Path)
if($key -match '<(D|P|Q|DP|DQ|InverseQ)>'){throw 'Do not install private signing material'}
$rsa=New-Object Security.Cryptography.RSACryptoServiceProvider
try{$rsa.PersistKeyInCsp=$false;$rsa.FromXmlString($key);if($rsa.KeySize -lt 3072){throw 'Minimum RSA key size is 3072 bits'}}finally{$rsa.Dispose()}
foreach($name in @('VueOn.Update.psm1','Invoke-Update.ps1','Invoke-Agent.ps1','Connect-Portal.ps1')){
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination (Join-Path $root $name)
}
[IO.File]::WriteAllText((Join-Path $root 'release-public.xml'),$key)
[IO.File]::WriteAllText((Join-Path $root 'config.json'),([ordered]@{automatic=(-not $DisableWeekly);minute=(Get-Random -Minimum 0 -Maximum 175)}|ConvertTo-Json -Compress))
# Check all existing player paths. Older insecure/custom ACLs require a technician;
# do not change their owner or grant privileges in the background.
Assert-VueOnProtectedPath $player
foreach($dir in @('Runtime','Modules','Maintenance')){Assert-VueOnProtectedPath (Join-Path $player $dir)}
foreach($name in @(Get-VueOnManagedPaths)+@('deployment-report.json')){Assert-VueOnProtectedPath (Join-Path $player $name)}
# Files created in this private directory must also be owned by the trusted group.
foreach($file in Get-ChildItem -LiteralPath $root -File){
    $acl=Get-Acl -LiteralPath $file.FullName;$acl.SetOwner($admin);Set-Acl -LiteralPath $file.FullName -AclObject $acl
}
$exe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$action=New-ScheduledTaskAction -Execute $exe -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $root 'Invoke-Agent.ps1'))
# The short native poll is control-plane only; release lookup occurs weekly or on command.
$trigger=New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(5) -RepetitionInterval ([TimeSpan]::FromMinutes(5))
$startup=New-ScheduledTaskTrigger -AtStartup
$principal=New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$settings=New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::FromMinutes(15)) -StartWhenAvailable
Register-ScheduledTask -TaskName 'VueOnPlayer-Update' -Action $action -Trigger @($trigger,$startup) -Principal $principal -Settings $settings | Out-Null
Write-Host 'Updater installed. Weekly release checks are enabled by default unless explicitly disabled; connect to portal separately. No player restart performed.'
