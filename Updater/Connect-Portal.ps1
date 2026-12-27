#Requires -Version 5.1
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
if ($PSScriptRoot -ine (Join-Path $env:ProgramFiles 'VueOnUpdater')) { throw 'Run the installed updater from its private administrator folder' }
Import-Module (Join-Path $PSScriptRoot 'VueOn.Update.psm1') -Force
Assert-VueOnProtectedPath $PSScriptRoot
Add-Type -AssemblyName System.Security
$endpoint='https://ygpemzlyrjnnlnirhggx.supabase.co/rest/v1/rpc/'
$anon='eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InlncGVtemx5cmpubmxuaXJoZ2d4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzY2OTU2MzYsImV4cCI6MjA5MjI3MTYzNn0.BdN4dmiBChJE4cqqmwW-2NWGlrg9q17qkx-CkCyc-Bg'
$secure=Read-Host 'Enter the one-time VueOn screen updater enrollment code' -AsSecureString
$ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try{$code=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)}finally{[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)}
if($code -notmatch '^[a-f0-9]{64}$'){throw 'Invalid enrollment code'}
$bytes=New-Object byte[] 32;$rng=[Security.Cryptography.RandomNumberGenerator]::Create()
try{$rng.GetBytes($bytes)}finally{$rng.Dispose()}
$token=([BitConverter]::ToString($bytes)).Replace('-','').ToLowerInvariant()
try {
    $null=Invoke-RestMethod -Method Post -Uri ($endpoint+'wu_enroll') -Headers @{apikey=$anon;Authorization="Bearer $anon"} -ContentType 'application/json' -Body (@{_code=$code;_token=$token}|ConvertTo-Json -Compress) -TimeoutSec 20
    $cipher=[Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($token),$null,[Security.Cryptography.DataProtectionScope]::LocalMachine)
    [IO.File]::WriteAllBytes((Join-Path $PSScriptRoot 'enrollment.bin'),$cipher)
    Write-Host 'Windows updater connected to the selected VueOn screen.'
}catch{throw 'Enrollment failed; generate a new one-time code in the portal.'}
