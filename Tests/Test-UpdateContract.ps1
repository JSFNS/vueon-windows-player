#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'Updater\VueOn.Update.psm1') -Force
function Assert($Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Reject([scriptblock]$Action,[string]$Name){$rejected=$false;try{& $Action|Out-Null}catch{$rejected=$true};Assert $rejected $Name}
Assert (Test-VueOnWeeklyWindow ([datetime]'2026-12-27T02:30:00') 30 '') 'Sunday window'
Assert (-not (Test-VueOnWeeklyWindow ([datetime]'2026-12-27T02:29:00') 30 '')) 'Stagger'
Assert (-not (Test-VueOnWeeklyWindow ([datetime]'2026-12-27T02:30:00') 30 '2026-12-27')) 'Once weekly'
Assert (-not (Test-VueOnWeeklyWindow ([datetime]'2026-12-27T05:00:00') 0 '')) 'Window end'
Assert (-not (Test-VueOnWeeklyWindow ([datetime]'2026-12-28T02:00:00') 0 '')) 'No weekday updates'
Reject {ConvertTo-VueOnVersion '1.0.0-beta'} 'No prerelease'
Reject {ConvertTo-VueOnVersion '1.0.0;foo'} 'No shell input'
$temp=Join-Path ([IO.Path]::GetTempPath()) ('vueon-updater-test-'+[guid]::NewGuid())
$null=New-Item -ItemType Directory -Path $temp
$rsa=New-Object Security.Cryptography.RSACryptoServiceProvider 3072
try {
    $rsa.PersistKeyInCsp=$false
    $key=Join-Path $temp 'public.xml';[IO.File]::WriteAllText($key,$rsa.ToXmlString($false))
    $manifest=Join-Path $temp 'update-manifest.json';$sig=Join-Path $temp 'update-manifest.sig'
    $m=@{schema=1;product='VueOnWindowsPlayer';version='1.1.0';archive='VueOn-Windows-Player-v1.1.0.zip';sha256=('a'*64);size=100}
    [IO.File]::WriteAllText($manifest,($m|ConvertTo-Json -Compress))
    [IO.File]::WriteAllText($sig,[Convert]::ToBase64String($rsa.SignData([IO.File]::ReadAllBytes($manifest),'SHA256')))
    Assert ((Read-VueOnSignedManifest $manifest $sig $key '1.1.0' '1.0.1').version -eq '1.1.0') 'Trusted signature'
    Reject {Read-VueOnSignedManifest $manifest $sig $key '1.1.0' '1.1.0'} 'Same version'
    Reject {Read-VueOnSignedManifest $manifest $sig $key '1.1.0' '1.2.0'} 'Downgrade'
    Reject {Read-VueOnSignedManifest $manifest $sig $key '1.2.0' '1.0.1'} 'Wrong target'
    $archive=Join-Path $temp 'fake.zip';[IO.File]::WriteAllBytes($archive,(New-Object byte[] 100))
    Reject {Expand-VueOnVerifiedPayload $archive $m (Join-Path $temp 'out')} 'Package hash mismatch'
    [IO.File]::AppendAllText($manifest,' ')
    Reject {Read-VueOnSignedManifest $manifest $sig $key '1.1.0' '1.0.1'} 'Tamper'
    $private=Join-Path $temp 'private.xml';[IO.File]::WriteAllText($private,$rsa.ToXmlString($true))
    Reject {Read-VueOnSignedManifest $manifest $sig $private '1.1.0' '1.0.1'} 'Private key cannot be installed'
    # Generate a genuine signed, disposable release using the same production signer.
    $payloadRoot=Join-Path $temp 'payload'
    $null=New-Item -ItemType Directory -Path $payloadRoot
    [IO.File]::WriteAllText((Join-Path $payloadRoot 'VERSION'),'1.1.0')
    foreach($name in Get-VueOnManagedPaths){
        $dest=Join-Path $payloadRoot $name
        $null=New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force
        Copy-Item -LiteralPath (Join-Path $root $name) -Destination $dest
    }
    $release=Join-Path $temp 'VueOn-Windows-Player-v1.1.0.zip'
    Compress-Archive -Path (Join-Path $payloadRoot '*') -DestinationPath $release
    $env:VUEON_RELEASE_PRIVATE_KEY_XML=$rsa.ToXmlString($true)
    $signedDir=Join-Path $temp 'signed'
    & (Join-Path $root 'Tools\New-UpdateManifest.ps1') -Archive $release -Version '1.1.0' -OutputDirectory $signedDir
    $verified=Read-VueOnSignedManifest (Join-Path $signedDir 'update-manifest.json') (Join-Path $signedDir 'update-manifest.sig') $key '1.1.0' '1.0.1'
    Assert ($verified.version -eq '1.1.0') 'Production signer and verifier interoperability'
    Assert ((Get-Content -LiteralPath (Join-Path $signedDir 'release-public.xml') -Raw) -ceq ($rsa.ToXmlString($false))) 'Only matching public key exported'
    Assert (-not (Test-Path Env:VUEON_RELEASE_PRIVATE_KEY_XML)) 'Signer clears disposable signing input'
    $out=Join-Path $temp 'verified'
    Expand-VueOnVerifiedPayload $release $verified $out
    Assert ((Get-Content -LiteralPath (Join-Path $out 'VERSION') -Raw) -eq '1.1.0') 'Verified ZIP extraction'
    foreach($name in Get-VueOnManagedPaths){Assert ((Get-FileHash -LiteralPath (Join-Path $root $name)).Hash -eq (Get-FileHash -LiteralPath (Join-Path $out $name)).Hash) ('Verified file: '+$name)}
    Write-Host 'Passed updater policy/signature regressions and actual signed release packaging/extraction (not physical update validation).'
}finally{$rsa.Dispose();Remove-Item -LiteralPath $temp -Recurse -Force}
