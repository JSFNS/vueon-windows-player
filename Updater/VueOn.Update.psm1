#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
function ConvertTo-VueOnVersion([string]$Value) {
    if ($Value -notmatch '^(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$') { throw 'Invalid stable version' }
    return [version]$Value
}
function Test-VueOnWeeklyWindow([datetime]$Now,[int]$Minute,[string]$LastWeek) {
    if ($Minute -lt 0 -or $Minute -ge 180) { throw 'Invalid weekly offset' }
    if ($Now.DayOfWeek -ne [DayOfWeek]::Sunday -or $Now.Hour -lt 2 -or $Now.Hour -ge 5) { return $false }
    return (($Now.Hour-2)*60+$Now.Minute -ge $Minute -and $Now.ToString('yyyy-MM-dd') -ne $LastWeek)
}
function Read-VueOnSignedManifest([string]$Manifest,[string]$Signature,[string]$PublicKey,[string]$Target,[string]$Installed) {
    $targetVersion = ConvertTo-VueOnVersion $Target
    if ($targetVersion -le (ConvertTo-VueOnVersion $Installed)) { throw 'Downgrade or same version refused' }
    $bytes = [IO.File]::ReadAllBytes($Manifest)
    if ($bytes.Length -gt 16384 -or $bytes.Length -eq 0) { throw 'Invalid manifest size' }
    $sig = [Convert]::FromBase64String([IO.File]::ReadAllText($Signature).Trim())
    $key = [IO.File]::ReadAllText($PublicKey)
    if ($key -match '<(D|P|Q|DP|DQ|InverseQ)>') { throw 'Public key file contains private material' }
    $rsa = New-Object Security.Cryptography.RSACryptoServiceProvider
    try {
        $rsa.PersistKeyInCsp = $false
        $rsa.FromXmlString($key)
        if ($rsa.KeySize -lt 3072 -or -not $rsa.VerifyData($bytes,'SHA256',$sig)) { throw 'Untrusted release signature' }
    } finally { $rsa.Dispose() }
    $m = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
    if ($m.schema -ne 1 -or $m.product -cne 'VueOnWindowsPlayer' -or $m.version -cne $Target -or
        $m.archive -cne "VueOn-Windows-Player-v$Target.zip" -or $m.sha256 -cnotmatch '^[a-f0-9]{64}$' -or
        $m.size -isnot [ValueType] -or $m.size -le 0 -or $m.size -gt 33554432) { throw 'Invalid signed manifest contract' }
    return $m
}
function Get-VueOnManagedPaths {
    @('Runtime/Start-VueOn.ps1',
      'Modules/VueOn.AutoSetup.psm1','Modules/VueOn.Autologon.psm1','Modules/VueOn.Bios.psm1',
      'Modules/VueOn.Branding.psm1','Modules/VueOn.Credentials.psm1','Modules/VueOn.Desktop.psm1','Modules/VueOn.Permissions.psm1',
      'Maintenance/Enter-Maintenance.ps1','Maintenance/Exit-Maintenance.ps1','Maintenance/Get-Status.ps1',
      'Maintenance/Repair-Branding.ps1','Maintenance/Repair-PlayerScreenSaver.ps1','Maintenance/Uninstall-VueOn.ps1')
}
function Expand-VueOnVerifiedPayload([string]$Archive,[object]$Manifest,[string]$Directory) {
    if ((Get-Item -LiteralPath $Archive).Length -ne $Manifest.size -or
        (Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash.ToLowerInvariant() -cne $Manifest.sha256) { throw 'Release package hash or size mismatch' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        $seen = @{}; $sum = 0L
        foreach ($e in $zip.Entries) {
            $name = $e.FullName.Replace('\','/')
            if ($name -match '(^/|(^|/)\.\.(/|$)|:|(^|/)\.(/|$))' -or $seen.ContainsKey($name)) { throw 'Unsafe or duplicate archive entry' }
            $seen[$name]=$true
            $sum += $e.Length
            if ($sum -gt 67108864) { throw 'Expanded package too large' }
        }
        foreach ($name in @('VERSION') + @(Get-VueOnManagedPaths)) {
            $entries = @($zip.Entries | Where-Object {$_.FullName.Replace('\','/') -ceq $name})
            if ($entries.Count -ne 1 -or $entries[0].Length -gt 1048576 -or $entries[0].Length -le 0) { throw "Required payload missing or invalid: $name" }
            $dest = Join-Path $Directory $name
            $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest)
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[0],$dest,$false)
            if ($name -ne 'VERSION') {
                $t=$null;$e=$null
                $null=[Management.Automation.Language.Parser]::ParseFile($dest,[ref]$t,[ref]$e)
                if ($e.Count -ne 0) { throw "Invalid PowerShell payload: $name" }
            }
        }
        if ((Get-Content -LiteralPath (Join-Path $Directory 'VERSION') -Raw).Trim() -cne $Manifest.version) { throw 'Payload version mismatch' }
    } finally { $zip.Dispose() }
}
function Assert-VueOnProtectedPath([string]$Path) {
    # All ancestors below the managed root must be regular files/directories.
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing reparse point' }
    $acl=Get-Acl -LiteralPath $Path
    $trusted=@('S-1-5-18','S-1-5-32-544')
    if ($acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -notin $trusted) { throw 'Managed path owner is not SYSTEM or Administrators' }
    $danger=[Security.AccessControl.FileSystemRights]'Write,Delete,DeleteSubdirectoriesAndFiles,ChangePermissions,TakeOwnership'
    foreach ($ace in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])) {
        if ($ace.AccessControlType -eq 'Allow' -and $ace.IdentityReference.Value -notin $trusted -and ($ace.FileSystemRights -band $danger)) { throw 'Managed path permits non-admin writes' }
    }
}
function Write-VueOnAtomicFile([string]$Path,[string]$Text) {
    $tmp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [IO.File]::WriteAllText($tmp,$Text,[Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tmp,$Path,$null) }
        else { [IO.File]::Move($tmp,$Path) }
    } finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
}
function Copy-VueOnAtomicFile([string]$Source,[string]$Destination) {
    $tmp=$Destination+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [IO.File]::Copy($Source,$tmp,$false)
        [IO.File]::Replace($tmp,$Destination,$null)
    } finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
}
function Get-VueOnAsset([string]$Url,[string]$Destination,[long]$Limit) {
    Add-Type -AssemblyName System.Net.Http
    $client=New-Object Net.Http.HttpClient
    $client.Timeout=[TimeSpan]::FromSeconds(60)
    $response=$null;$input=$null;$output=$null
    try {
        $response=$client.GetAsync($Url,[Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
        $null=$response.EnsureSuccessStatusCode()
        if ($response.RequestMessage.RequestUri.Scheme -ne 'https') { throw 'Non HTTPS redirect refused' }
        if ($null -ne $response.Content.Headers.ContentLength -and $response.Content.Headers.ContentLength -gt $Limit) { throw 'Asset exceeds limit' }
        $input=$response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $output=[IO.File]::Open($Destination,[IO.FileMode]::CreateNew)
        $buffer=New-Object byte[] 16384;$total=0L
        while (($n=$input.Read($buffer,0,$buffer.Length)) -gt 0) { $total+=$n;if($total -gt $Limit){throw 'Asset exceeds limit'};$output.Write($buffer,0,$n) }
    } finally {
        if ($output){$output.Dispose()};if($input){$input.Dispose()};if($response){$response.Dispose()};$client.Dispose()
    }
}
Export-ModuleMember -Function *-VueOn*
