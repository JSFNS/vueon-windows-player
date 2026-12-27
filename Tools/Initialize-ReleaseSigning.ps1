#Requires -Version 5.1
# Run on the repository owner's trusted workstation, not on an endpoint or in CI.
# Requires an authenticated GitHub CLI with permission to manage repository secrets.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$PublicKeyPath,[switch]$StartPilotRelease)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$repo='JSFNS/vueon-windows-player'
$secretName='VUEON_RELEASE_PRIVATE_KEY_XML'
if(-not (Get-Command gh -ErrorAction SilentlyContinue)){throw 'Install and authenticate the official GitHub CLI first.'}
& gh auth status --hostname github.com
if($LASTEXITCODE -ne 0){throw 'GitHub CLI authorization required.'}
$listed=& gh secret list --repo $repo --json name
if($LASTEXITCODE -ne 0){throw 'Unable to verify existing secrets. Refusing key creation.'}
if(@($listed|ConvertFrom-Json|Where-Object {$_.name -eq $secretName}).Count -gt 0){throw 'Signing key already exists. Do not silently rotate it.'}
$path=[IO.Path]::GetFullPath($PublicKeyPath)
if(Test-Path -LiteralPath $path){throw 'Public key output already exists; refusing overwrite.'}
if(-not (Test-Path -LiteralPath (Split-Path -Parent $path) -PathType Container)){throw 'Public key parent directory must exist.'}
$rsa=New-Object Security.Cryptography.RSACryptoServiceProvider 3072
try{
  $rsa.PersistKeyInCsp=$false
  $public=$rsa.ToXmlString($false)
  [IO.File]::WriteAllText($path,$public,[Text.UTF8Encoding]::new($false))
  try {
    # The private half is sent only to the official GitHub CLI over stdin.
    # Never pass it as an argument, log it, write it to disk or copy it to chat.
    $rsa.ToXmlString($true) | & gh secret set $secretName --repo $repo
    if($LASTEXITCODE -ne 0){throw 'GitHub rejected the signing secret.'}
  } catch {
    Remove-Item -LiteralPath $path -Force
    throw
  }
  Write-Host ('Public key: '+$path)
  Write-Host ('Public key SHA-256: '+(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant())
  Write-Host 'Release signing secret provisioned. Keep the public key fingerprint in your trusted administration records.'
  if($StartPilotRelease){
    & gh workflow run windows-preview.yml --repo $repo --ref main
    if($LASTEXITCODE -ne 0){throw 'Secret is provisioned; dispatch the Windows workflow from Actions manually.'}
    Write-Host 'Signed pilot release workflow dispatched. Verify publication before installation.'
  }
}finally{$rsa.Dispose()}
