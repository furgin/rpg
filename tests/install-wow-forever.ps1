# Run with: pwsh -NoProfile -File tests/install-wow-forever.ps1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repoRoot = Split-Path -Parent $PSScriptRoot
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$fixture = Join-Path $tempRoot ('rpg-install-test-' + [guid]::NewGuid().ToString('N'))
$fixtureRepo = Join-Path $fixture 'repo [development]'
$fixtureScripts = Join-Path $fixtureRepo 'skills\install-wow-forever\scripts'
$installer = Join-Path $fixtureScripts 'Install-Addon.ps1'
$client = Join-Path $fixture 'World of Warcraft\_forever_'
$source = Join-Path $fixtureRepo 'RPG'
$destination = Join-Path $client 'Interface\AddOns\RPG'
$savedEnvironmentPath = $env:WOW_FOREVER_PATH
$discoveryDriveName = $null
$passed = 0

function Assert-True {
    param([bool] $Condition, [string] $Message)
    if (-not $Condition) { throw $Message }
}

function Pass {
    param([string] $Message)
    $script:passed++
    Write-Output "PASS $Message"
}

function Assert-Throws {
    param([scriptblock] $Run, [string] $ExpectedMessage)
    try { & $Run | Out-Null } catch {
        Assert-True ($_.Exception.Message -like "*$ExpectedMessage*") "Unexpected error: $_"
        return
    }
    throw "Expected an error containing: $ExpectedMessage"
}

function Invoke-TestDiscovery {
    param([string] $Mode = 'Check')

    # A session-local PSDrive confines discovery to the fake game directories.
    function Get-PSDrive {
        param([string] $PSProvider)
        [pscustomobject]@{ Root = "${discoveryDriveName}:\" }
    }
    & $installer -Mode $Mode
}

try {
    $null = [IO.Directory]::CreateDirectory($fixtureScripts)
    $null = [IO.Directory]::CreateDirectory($client)
    Copy-Item -LiteralPath (Join-Path $repoRoot 'RPG') -Destination $fixtureRepo -Recurse
    Copy-Item -LiteralPath (Join-Path $repoRoot 'skills\install-wow-forever\scripts\Install-Addon.ps1') -Destination $installer
    [IO.File]::WriteAllText((Join-Path $client 'Wow.exe'), 'fake client')
    $null = [IO.Directory]::CreateDirectory((Join-Path $source 'Media'))
    [IO.File]::WriteAllText((Join-Path $source 'Media\example.txt'), 'nested asset')

    # Work from a different directory, with wildcard characters in the repo path.
    Push-Location $fixture
    try {
        $state = & $installer -ClientPath $client | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Missing' -and $state.InstallationNeeded) 'Expected a missing installation.'
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $client 'Interface'))) 'Check created game directories.'
        Pass 'missing installation detected without writes, independent of working directory'

        $state = & $installer -Mode Install -ClientPath $client | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Current' -and $state.Action -eq 'Installed') 'First install failed.'
        Assert-True ((Get-Content -LiteralPath (Join-Path $destination 'Media\example.txt') -Raw) -eq 'nested asset') 'Nested asset was not copied.'
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $destination 'skills'))) 'Installed development tools.'
        Pass 'first installation copies only the add-on tree and verifies hashes'

        $installedToc = Join-Path $destination 'RPG.toc'
        $oldTime = [datetime]::new(2001, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
        (Get-Item -LiteralPath $installedToc).LastWriteTimeUtc = $oldTime
        $state = & $installer -Mode Install -ClientPath $client | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Current' -and -not $state.InstallationNeeded -and $state.Action -eq 'None') 'Current install was not a no-op.'
        Assert-True ((Get-Item -LiteralPath $installedToc).LastWriteTimeUtc -eq $oldTime) 'Current files were rewritten.'
        Pass 'current installation is a no-op even when timestamps differ'

        $changedSource = Join-Path $source 'Core.lua'
        $originalTime = (Get-Item -LiteralPath $changedSource).LastWriteTimeUtc
        $bytes = [IO.File]::ReadAllBytes($changedSource)
        $bytes[0] = $bytes[0] -bxor 1
        [IO.File]::WriteAllBytes($changedSource, $bytes)
        (Get-Item -LiteralPath $changedSource).LastWriteTimeUtc = $originalTime
        $state = & $installer -ClientPath $client | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Outdated' -and $state.ChangedFiles -contains 'Core.lua') 'Same-version content change was not detected.'
        Pass 'content changes are detected despite matching version, size, and timestamp'

        Remove-Item -LiteralPath (Join-Path $destination 'UI.lua')
        [IO.File]::WriteAllText((Join-Path $destination 'obsolete.lua'), 'stale')
        $state = & $installer -ClientPath $client | ConvertFrom-Json
        Assert-True ($state.MissingFiles -contains 'UI.lua') 'Missing installed file was not detected.'
        Assert-True ($state.ExtraFiles -contains 'obsolete.lua') 'Obsolete installed file was not detected.'
        Assert-True (Test-Path -LiteralPath (Join-Path $destination 'obsolete.lua')) 'Check deleted an installed file.'
        Pass 'missing and obsolete files are reported without writes'

        $settings = Join-Path $client 'WTF\Account\Test\SavedVariables\RPG.lua'
        $neighbor = Join-Path $client 'Interface\AddOns\OtherAddon\OtherAddon.toc'
        $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $settings))
        $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $neighbor))
        [IO.File]::WriteAllText($settings, 'RPGPhrasebooksDB = { keep = true }')
        [IO.File]::WriteAllText($neighbor, 'keep other add-on')
        $state = & $installer -Mode Install -ClientPath $client | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Current' -and $state.Action -eq 'Updated') 'Update failed.'
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $destination 'obsolete.lua'))) 'Stale file survived update.'
        Assert-True ((Get-Content -LiteralPath $settings -Raw) -eq 'RPGPhrasebooksDB = { keep = true }') 'Saved settings changed.'
        Assert-True ((Get-Content -LiteralPath $neighbor -Raw) -eq 'keep other add-on') 'Other add-on changed.'
        Pass 'update removes stale files and preserves saved variables and other add-ons'

        $state = & $installer -ClientPath (Split-Path -Parent $client) | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Current' -and $state.ClientPath -eq $client) 'Shared WoW root was not resolved.'
        $state = & $installer -ClientPath 'World of Warcraft' | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Current' -and $state.ClientPath -eq $client) 'Relative client path was not resolved from the current directory.'
        $env:WOW_FOREVER_PATH = $client
        $state = & $installer | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Current') 'Environment path was not used.'
        $env:WOW_FOREVER_PATH = Join-Path $fixture 'nonexistent client'
        $state = & $installer -ClientPath $client | ConvertFrom-Json
        Assert-True ($state.Status -eq 'Current') 'Explicit client did not override environment.'
        Pass 'shared root, relative, and environment paths work, with explicit path taking precedence'

        $env:WOW_FOREVER_PATH = $null
        $discoveryRoot = Join-Path $fixture 'discovery'
        $null = [IO.Directory]::CreateDirectory($discoveryRoot)
        $discoveryDriveName = @('Z', 'Y', 'X', 'W', 'V' | Where-Object {
            -not (Microsoft.PowerShell.Management\Get-PSDrive -Name $_ -ErrorAction SilentlyContinue)
        })[0]
        Assert-True ([bool] $discoveryDriveName) 'No spare session drive name for discovery tests.'
        $null = New-PSDrive -Name $discoveryDriveName -PSProvider FileSystem -Root $discoveryRoot -Scope Script
        $state = Invoke-TestDiscovery | ConvertFrom-Json
        Assert-True ($state.Status -eq 'ClientNotFound' -and $null -eq $state.InstallationNeeded) 'Missing client was not reported.'
        Assert-Throws { Invoke-TestDiscovery -Mode Install } 'ClientNotFound'
        Pass 'undiscovered client is reported and installation is refused'

        foreach ($location in @('World of Warcraft', 'Games\World of Warcraft')) {
            $discoveredClient = Join-Path $discoveryRoot "$location\_forever_"
            $null = [IO.Directory]::CreateDirectory($discoveredClient)
            [IO.File]::WriteAllText((Join-Path $discoveredClient 'Wow.exe'), 'fake client')
        }
        $state = Invoke-TestDiscovery | ConvertFrom-Json
        Assert-True ($state.Status -eq 'MultipleClients' -and $state.ClientCandidates.Count -eq 2) 'Ambiguous clients were not reported.'
        Assert-Throws { Invoke-TestDiscovery -Mode Install } 'MultipleClients'
        $writes = @(Get-ChildItem -LiteralPath $discoveryRoot -Directory -Recurse | Where-Object Name -eq 'Interface')
        Assert-True ($writes.Count -eq 0) 'Ambiguous discovery wrote to a client.'
        Pass 'multiple clients require selection before installation'

        $retailClient = Join-Path $fixture '_retail_'
        $null = [IO.Directory]::CreateDirectory($retailClient)
        [IO.File]::WriteAllText((Join-Path $retailClient 'Wow.exe'), 'wrong flavor')
        Assert-Throws { & $installer -Mode Install -ClientPath $retailClient } 'Not a WoW Forever client'
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $retailClient 'Interface'))) 'Wrote into a different game flavor.'
        Pass 'wrong client flavor is rejected without fallback or writes'

        Remove-Item -LiteralPath (Join-Path $source 'RPG.toc')
        $before = (Get-FileHash -LiteralPath $installedToc).Hash
        Assert-Throws { & $installer -Mode Install -ClientPath $client } 'Cannot find the repository add-on'
        Assert-True ((Get-FileHash -LiteralPath $installedToc).Hash -eq $before) 'Invalid source changed the installed add-on.'
        Copy-Item -LiteralPath (Join-Path $repoRoot 'RPG\RPG.toc') -Destination $source
        Pass 'invalid source fails before replacing the installed add-on'

        $outside = Join-Path $fixture 'outside'
        $null = [IO.Directory]::CreateDirectory($outside)
        $sentinel = Join-Path $outside 'keep.txt'
        [IO.File]::WriteAllText($sentinel, 'keep junction target')
        foreach ($linkRoot in @($source, $destination)) {
            $link = Join-Path $linkRoot 'linked'
            $null = New-Item -ItemType Junction -Path $link -Target $outside
            try {
                Assert-Throws { & $installer -Mode Install -ClientPath $client } 'symlink or junction'
                Assert-True ((Get-Content -LiteralPath $sentinel -Raw) -eq 'keep junction target') 'Junction target was changed.'
                Assert-True (Test-Path -LiteralPath $installedToc) 'Link rejection removed the installation.'
            } finally {
                [IO.Directory]::Delete($link)
            }
        }
        Pass 'source and destination junctions are rejected before any deletion'

        $linkedClient = Join-Path $fixture 'linked client\_forever_'
        $null = [IO.Directory]::CreateDirectory((Join-Path $linkedClient 'Interface'))
        [IO.File]::WriteAllText((Join-Path $linkedClient 'Wow.exe'), 'fake client')
        $link = Join-Path $linkedClient 'Interface\AddOns'
        $null = New-Item -ItemType Junction -Path $link -Target $outside
        try {
            Assert-Throws { & $installer -Mode Install -ClientPath $linkedClient } 'symlink or junction'
            Assert-True (-not (Test-Path -LiteralPath (Join-Path $outside 'RPG'))) 'Wrote through an ancestor junction.'
        } finally {
            [IO.Directory]::Delete($link)
        }
        Pass 'junctions in destination ancestors are rejected'
    } finally {
        Pop-Location
    }

    Write-Output "$passed installation checks passed."
} finally {
    $env:WOW_FOREVER_PATH = $savedEnvironmentPath
    if ($discoveryDriveName -and (Get-PSDrive -Name $discoveryDriveName -ErrorAction SilentlyContinue)) {
        Remove-PSDrive -Name $discoveryDriveName
    }
    # Verify the absolute recursive-cleanup target stays within the temp directory.
    $cleanupTarget = [IO.Path]::GetFullPath($fixture)
    $tempPrefix = $tempRoot.TrimEnd('\') + '\'
    if (-not $cleanupTarget.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase) -or
        (Split-Path -Leaf $cleanupTarget) -notlike 'rpg-install-test-*') {
        throw "Refusing cleanup outside the test fixture: $cleanupTarget"
    }
    if (Test-Path -LiteralPath $cleanupTarget) {
        Remove-Item -LiteralPath $cleanupTarget -Recurse -Force
    }
}
