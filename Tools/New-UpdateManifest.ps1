#Requires -Version 5.1
param([Parameter(Mandatory)][string]$Archive,[Parameter(Mandatory)][string]$Version,[Parameter(Mandatory)][string]$OutputDirectory)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if($Version -notmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'){throw 'Stable version required'}
if([IO.Path]::GetFileName($Archive) -cne "VueOn-Windows-Player-v$Version.zip"){throw 'Invalid archive name'}
if([string]::IsNullOrWhiteSpace($env:VUEON_RELEASE_PRIVATE_KEY_XML)){throw 'Protected release signing secret not configured'}
$null=New-Item -ItemType Directory -Path $OutputDirectory -Force
$manifest=Join-Path $OutputDirectory 'update-manifest.json'
$sig=Join-Path $OutputDirectory 'update-manifest.sig'
$payload=[ordered]@{schema=1;product='VueOnWindowsPlayer';version=$Version;archive=[IO.Path]::GetFileName($Archive);sha256=(Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash.ToLowerInvariant();size=(Get-Item -LiteralPath $Archive).Length}
[IO.File]::WriteAllText($manifest,($payload|ConvertTo-Json -Compress),[Text.UTF8Encoding]::new($false))
$rsa=New-Object Security.Cryptography.RSACryptoServiceProvider
try{
    $rsa.PersistKeyInCsp=$false;$rsa.FromXmlString($env:VUEON_RELEASE_PRIVATE_KEY_XML)
    if($rsa.KeySize -lt 3072 -or $rsa.PublicOnly){throw 'Required private signing key not available'}
    [IO.File]::WriteAllText((Join-Path $OutputDirectory 'release-public.xml'),$rsa.ToXmlString($false),[Text.UTF8Encoding]::new($false))
    $signature=$rsa.SignData([IO.File]::ReadAllBytes($manifest),'SHA256')
    [IO.File]::WriteAllText($sig,[Convert]::ToBase64String($signature))
}finally{$rsa.Dispose();Remove-Item Env:VUEON_RELEASE_PRIVATE_KEY_XML -ErrorAction SilentlyContinue}
