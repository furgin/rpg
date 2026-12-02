[CmdletBinding()]
param(
    [ValidateSet('Check', 'Install')]
    [string] $Mode = 'Check',
    [string] $ClientPath
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Resolve-ForeverClient {
    param([string] $Path)

    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if ((Split-Path -Leaf $fullPath) -ine '_forever_') {
        $fullPath = Join-Path $fullPath '_forever_'
    }
    if ((Test-Path -LiteralPath $fullPath -PathType Container) -and
        (Test-Path -LiteralPath (Join-Path $fullPath 'Wow.exe') -PathType Leaf)) {
        return (Get-Item -LiteralPath $fullPath).FullName
    }
}

function Assert-NoReparsePoints {
    param([string] $Path)

    # Inspect existing ancestors too: Interface or AddOns could be a junction.
    $cursor = [IO.Path]::GetFullPath($Path)
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            $item = Get-Item -LiteralPath $cursor -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Refusing a symlink or junction in the add-on path: $cursor"
            }
        }
        $cursor = Split-Path -Parent $cursor
    }
}

function Get-AddonFiles {
    param([string] $Root)

    Assert-NoReparsePoints $Root
    $files = @{}
    if (Test-Path -LiteralPath $Root) {
        if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
            throw "The add-on path is not a directory: $Root"
        }
        foreach ($entry in Get-ChildItem -LiteralPath $Root -Force -Recurse) {
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Refusing a symlink or junction in the add-on tree: $($entry.FullName)"
            }
            if (-not $entry.PSIsContainer) {
                $relativePath = $entry.FullName.Substring($Root.Length + 1)
                $files[$relativePath] = (Get-FileHash -LiteralPath $entry.FullName -Algorithm SHA256).Hash
            }
        }
    }
    return $files
}

function Get-InstallationState {
    param([hashtable] $SourceFiles, [string] $Destination)

    $exists = Test-Path -LiteralPath $Destination -PathType Container
    $installedFiles = Get-AddonFiles $Destination
    $missing = @($SourceFiles.Keys | Where-Object { -not $installedFiles.ContainsKey($_) } | Sort-Object)
    $changed = @($SourceFiles.Keys | Where-Object {
        $installedFiles.ContainsKey($_) -and $SourceFiles[$_] -ne $installedFiles[$_]
    } | Sort-Object)
    $extra = @($installedFiles.Keys | Where-Object { -not $SourceFiles.ContainsKey($_) } | Sort-Object)
    $status = 'Current'
    if (-not $exists) {
        $status = 'Missing'
    } elseif ($missing.Count -or $changed.Count -or $extra.Count) {
        $status = 'Outdated'
    }

    return [pscustomobject][ordered]@{
        Status = $status
        InstallationNeeded = ($status -ne 'Current')
        ClientPath = $script:resolvedClient
        AddonPath = $Destination
        MissingFiles = $missing
        ChangedFiles = $changed
        ExtraFiles = $extra
        Action = 'None'
    }
}

$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
$source = Join-Path $repoRoot 'RPG'
if (-not (Test-Path -LiteralPath (Join-Path $source 'RPG.toc') -PathType Leaf)) {
    throw "Cannot find the repository add-on: $source"
}
$sourceFiles = Get-AddonFiles $source

$hint = $ClientPath
if (-not $hint) { $hint = $env:WOW_FOREVER_PATH }
if ($hint) {
    $clients = @(Resolve-ForeverClient $hint)
    if ($clients.Count -ne 1) {
        throw "Not a WoW Forever client (expected _forever_\Wow.exe): $hint"
    }
} else {
    $clients = @(
        foreach ($drive in Get-PSDrive -PSProvider FileSystem) {
            # Skip aliases such as Temp: and network shares; do not scan disks recursively.
            if ($drive.Root -notmatch '^[A-Za-z]:\\$') { continue }
            foreach ($location in @(
                'World of Warcraft',
                'Games\World of Warcraft',
                'Program Files\World of Warcraft',
                'Program Files (x86)\World of Warcraft'
            )) {
                Resolve-ForeverClient (Join-Path $drive.Root $location)
            }
        }
    ) | Sort-Object -Unique
    $clients = @($clients)
}

if ($clients.Count -ne 1) {
    $status = 'ClientNotFound'
    if ($clients.Count -gt 1) { $status = 'MultipleClients' }
    if ($Mode -eq 'Install') {
        throw "$status. Pass -ClientPath with the intended _forever_ directory. Candidates: $($clients -join ', ')"
    }
    [pscustomobject]@{
        Status = $status
        InstallationNeeded = $null
        ClientCandidates = $clients
        Action = 'None'
    } | ConvertTo-Json -Depth 4
    return
}

$resolvedClient = $clients[0]
$addonsRoot = [IO.Path]::GetFullPath((Join-Path $resolvedClient 'Interface\AddOns'))
$destination = [IO.Path]::GetFullPath((Join-Path $addonsRoot 'RPG'))

# Verify the absolute deletion target is exactly the intended client's RPG directory.
$expectedDestination = [IO.Path]::GetFullPath((Join-Path $resolvedClient 'Interface\AddOns\RPG'))
if ($destination -ine $expectedDestination -or
    (Split-Path -Parent $destination) -ine $addonsRoot -or
    (Split-Path -Leaf $destination) -ine 'RPG') {
    throw "Refusing an unexpected destination: $destination"
}
$separator = [IO.Path]::DirectorySeparatorChar
if ($destination -ieq $source -or
    $destination.StartsWith("$source$separator", [StringComparison]::OrdinalIgnoreCase) -or
    $source.StartsWith("$destination$separator", [StringComparison]::OrdinalIgnoreCase)) {
    throw 'The source and destination add-on directories must not overlap.'
}

$state = Get-InstallationState $sourceFiles $destination
if ($Mode -eq 'Install' -and $state.InstallationNeeded) {
    $previousStatus = $state.Status
    Assert-NoReparsePoints $destination
    if (Test-Path -LiteralPath $destination) {
        Remove-Item -LiteralPath $destination -Recurse -Force
    }
    $null = New-Item -ItemType Directory -Path $addonsRoot -Force
    Copy-Item -LiteralPath $source -Destination $addonsRoot -Recurse -Force
    $state = Get-InstallationState $sourceFiles $destination
    if ($state.InstallationNeeded) {
        throw "Post-install hash verification failed for $destination"
    }
    $state.Action = 'Updated'
    if ($previousStatus -eq 'Missing') { $state.Action = 'Installed' }
}

$state | ConvertTo-Json -Depth 4
