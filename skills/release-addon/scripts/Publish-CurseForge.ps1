#requires -Version 7.0
[CmdletBinding()]
param(
    [ValidateSet('Plan', 'Upload')]
    [string] $Mode = 'Plan',
    [Parameter(Mandatory)]
    [string] $ArchivePath,
    [Parameter(Mandatory)]
    [string] $ChangelogPath,
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Fa-f0-9]{64}$')]
    [string] $ExpectedSHA256,
    [ValidateRange(1, 2147483647)]
    [int] $ProjectId = 1846480,
    [ValidateSet('alpha', 'beta', 'release')]
    [string] $ReleaseType = 'release',
    [ValidateNotNullOrEmpty()]
    [string[]] $GameVersionNames = @('1.60.1'),
    [switch] $ManualRelease
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression
$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))

function Get-CurseForgeToken {
    $token = [Environment]::GetEnvironmentVariable('CURSEFORGE_API_KEY')
    if ([string]::IsNullOrWhiteSpace($token)) {
        $envPath = Join-Path $repoRoot '.env'
        $entries = @()
        if (Test-Path -LiteralPath $envPath -PathType Leaf) {
            foreach ($line in [IO.File]::ReadAllLines($envPath)) {
                if ($line -cmatch '^\s*(?:export\s+)?CURSEFORGE_API_KEY\s*=\s*(.*)$') {
                    $entries += $Matches[1].Trim()
                }
            }
        }
        if ($entries.Count -gt 1) { throw 'More than one CURSEFORGE_API_KEY entry exists in .env.' }
        if ($entries.Count -eq 1) {
            $token = $entries[0]
            if ($token.StartsWith('"') -or $token.StartsWith("'")) {
                if ($token -notmatch '^(["''])(.*?)\1\s*(?:#.*)?$') {
                    throw 'Invalid quoted CURSEFORGE_API_KEY entry in .env.'
                }
                $token = $Matches[2]
            } else {
                $token = ($token -replace '\s+#.*$', '').Trim()
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($token)) {
        throw 'Set CURSEFORGE_API_KEY in the environment or the repository .env file.'
    }
    if ($token -match '\s') { throw 'CURSEFORGE_API_KEY must not contain whitespace.' }
    return $token
}

$archiveFile = Get-Item -LiteralPath $ArchivePath
if ($archiveFile.PSIsContainer -or $archiveFile.Extension -ine '.zip') { throw 'ArchivePath must be a ZIP file.' }
$hash = (Get-FileHash -LiteralPath $archiveFile.FullName -Algorithm SHA256).Hash
if ($hash -ine $ExpectedSHA256) { throw 'The ZIP does not match the expected release SHA-256. Rebuild or select the correct artifact.' }
$changelogFile = Get-Item -LiteralPath $ChangelogPath
if ($changelogFile.PSIsContainer) { throw 'ChangelogPath must be a text file.' }
$changelog = [IO.File]::ReadAllText($changelogFile.FullName)
if ([string]::IsNullOrWhiteSpace($changelog)) { throw 'The changelog must not be empty.' }
foreach ($name in $GameVersionNames) {
    if ([string]::IsNullOrWhiteSpace($name)) { throw 'Game version names must not be empty.' }
}

$archive = [IO.Compression.ZipFile]::OpenRead($archiveFile.FullName)
try {
    $tocEntries = @($archive.Entries | Where-Object FullName -CEQ 'RPG/RPG.toc')
    if ($tocEntries.Count -ne 1) { throw 'The ZIP must contain exactly one RPG/RPG.toc.' }
    foreach ($entry in $archive.Entries) {
        if (-not $entry.FullName.StartsWith('RPG/', [StringComparison]::Ordinal) -or
            $entry.FullName -match '\\|(?:^|/)\.\.(?:/|$)') {
            throw 'The ZIP must contain only the RPG/ add-on directory.'
        }
    }
    $reader = [IO.StreamReader]::new($tocEntries[0].Open())
    try { $toc = $reader.ReadToEnd() } finally { $reader.Dispose() }
} finally { $archive.Dispose() }
$versions = [regex]::Matches($toc, '(?m)^##\s*Version\s*:\s*([^\r\n]+)')
if ($versions.Count -ne 1) { throw 'The packaged RPG.toc must contain exactly one Version field.' }
$version = $versions[0].Groups[1].Value.Trim()
if ($version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?(?:\+[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?$') {
    throw 'The packaged RPG.toc must contain a valid release version.'
}

$endpoint = "https://wow.curseforge.com/api/projects/$ProjectId/upload-file"
$metadata = [ordered]@{
    changelog = $changelog
    changelogType = 'markdown'
    displayName = "RPG Phrasebooks $version"
    gameVersionNames = @($GameVersionNames)
    releaseType = $ReleaseType
}
if ($ManualRelease) { $metadata.isMarkedForManualRelease = $true }
$result = [ordered]@{
    Status = 'Planned'
    ProjectId = $ProjectId
    Version = $version
    ArchivePath = $archiveFile.FullName
    SHA256 = $hash
    Endpoint = $endpoint
    Metadata = $metadata
}
if ($Mode -eq 'Upload') {
    $token = Get-CurseForgeToken
    try {
        $response = Invoke-RestMethod -Uri $endpoint -Method Post -Headers @{ 'X-Api-Token' = $token } -Form @{
            metadata = ($metadata | ConvertTo-Json -Depth 5 -Compress)
            file = $archiveFile
        } -MaximumRedirection 0 -MaximumRetryCount 0 -TimeoutSec 60 -Verbose:$false -Debug:$false
    } catch {
        # Do not echo server bodies or exception details that could contain credentials.
        throw 'CurseForge upload failed. Check the project files before retrying: the request may have reached the server.'
    } finally { $token = $null }
    $fileId = 0L
    if ($null -eq $response -or $null -eq $response.PSObject.Properties['id'] -or
        -not [long]::TryParse([string]$response.id, [ref]$fileId) -or $fileId -le 0) {
        throw 'CurseForge returned no valid file ID. Check the project files before retrying; upload status is unknown.'
    }
    $result.Status = 'Uploaded'
    $result.FileId = $fileId
}
[pscustomobject]$result | ConvertTo-Json -Depth 6
