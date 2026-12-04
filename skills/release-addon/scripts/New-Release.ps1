[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression

$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
$source = Join-Path $repoRoot 'RPG'
$outputDirectory = Join-Path $repoRoot 'dist'

function Assert-NoReparsePoints {
    param([string] $Path)
    $cursor = $Path
    while ($cursor) {
        if ((Test-Path -LiteralPath $cursor) -and
            ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing a symlink or junction in the release path: $cursor"
        }
        $cursor = Split-Path -Parent $cursor
    }
}

function Get-PackageFiles {
    param([string] $Directory)
    foreach ($item in Get-ChildItem -LiteralPath $Directory -Force) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Refusing a symlink or junction in the add-on source: $($item.FullName)"
        }
        if ($item.PSIsContainer) { Get-PackageFiles $item.FullName }
        else { $item }
    }
}

Assert-NoReparsePoints $source
Assert-NoReparsePoints $outputDirectory
$toc = Join-Path $source 'RPG.toc'
if (-not (Test-Path -LiteralPath $toc -PathType Leaf)) {
    throw "Cannot find RPG/RPG.toc in the repository: $repoRoot"
}
$files = @(Get-PackageFiles $source | Sort-Object FullName)
$tocLines = [IO.File]::ReadAllLines($toc)
$versions = @($tocLines | Where-Object { $_ -match '^##\s*Version\s*:' })
if ($versions.Count -ne 1) { throw 'RPG.toc must contain exactly one ## Version: field.' }
$version = ($versions[0] -replace '^##\s*Version\s*:\s*', '').Trim()
if ($version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?(?:\+[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?$') {
    throw 'RPG.toc Version must be a filename-safe version such as 0.1.0 or 0.2.0-beta.1.'
}
$sourcePrefix = $source + [IO.Path]::DirectorySeparatorChar
foreach ($line in $tocLines) {
    $reference = $line.Trim()
    if (-not $reference -or $reference.StartsWith('#')) { continue }
    $path = [IO.Path]::GetFullPath((Join-Path $source $reference))
    if (-not $path.StartsWith($sourcePrefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "TOC file reference is outside RPG/: $reference"
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Missing TOC file reference: $reference"
    }
}

$archivePath = Join-Path $outputDirectory "RPG-Phrasebooks-$version.zip"
Assert-NoReparsePoints $archivePath
$null = [IO.Directory]::CreateDirectory($outputDirectory)
$temporaryPath = Join-Path $outputDirectory ('.release-' + [guid]::NewGuid().ToString('N') + '.zip')
$entries = [ordered]@{}
try {
    $stream = [IO.File]::Open($temporaryPath, [IO.FileMode]::CreateNew)
    try {
        $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create, $true)
        try {
            foreach ($file in $files) {
                $entryName = 'RPG/' + $file.FullName.Substring($sourcePrefix.Length).Replace('\', '/')
                $bytes = [IO.File]::ReadAllBytes($file.FullName)
                if ($entryName -ceq 'RPG/Build.lua') {
                    $build = [Text.Encoding]::UTF8.GetString($bytes)
                    $debugFlag = '(?m)^RPG\.CommsDebug = (?:true|false)(?=\r?$)'
                    if ([regex]::Matches($build, $debugFlag).Count -ne 1) {
                        throw 'Build.lua must contain exactly one RPG.CommsDebug flag.'
                    }
                    $bytes = [Text.Encoding]::UTF8.GetBytes([regex]::Replace($build, $debugFlag, 'RPG.CommsDebug = false'))
                }
                $entries[$entryName] = [Convert]::ToBase64String($bytes)
                $entry = $archive.CreateEntry($entryName, [IO.Compression.CompressionLevel]::Optimal)
                # Stable timestamps make repeated builds of unchanged source identical.
                $entry.LastWriteTime = [DateTimeOffset]::new(2000, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
                $entryStream = $entry.Open()
                try { $entryStream.Write($bytes, 0, $bytes.Length) }
                finally { $entryStream.Dispose() }
            }
        } finally { $archive.Dispose() }
    } finally { $stream.Dispose() }

    $stream = [IO.File]::OpenRead($temporaryPath)
    try {
        $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Read)
        try {
            if ($archive.Entries.Count -ne $entries.Count) { throw 'Archive file count does not match the source.' }
            $seen = @{}
            foreach ($entry in $archive.Entries) {
                if (-not $entries.Contains($entry.FullName) -or $seen.ContainsKey($entry.FullName)) {
                    throw "Unexpected or duplicate archive entry: $($entry.FullName)"
                }
                $seen[$entry.FullName] = $true
                $entryStream = $entry.Open()
                $buffer = [IO.MemoryStream]::new()
                try {
                    $entryStream.CopyTo($buffer)
                    if ([Convert]::ToBase64String($buffer.ToArray()) -cne $entries[$entry.FullName]) {
                        throw "Archive contents differ from the source: $($entry.FullName)"
                    }
                } finally { $buffer.Dispose(); $entryStream.Dispose() }
            }
        } finally { $archive.Dispose() }
    } finally { $stream.Dispose() }

    Move-Item -LiteralPath $temporaryPath -Destination $archivePath -Force
    [pscustomobject][ordered]@{
        Version = $version
        ArchivePath = $archivePath
        SHA256 = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash
        FileCount = $entries.Count
        Files = @($entries.Keys)
    } | ConvertTo-Json
} finally {
    if (Test-Path -LiteralPath $temporaryPath) { Remove-Item -LiteralPath $temporaryPath }
}
