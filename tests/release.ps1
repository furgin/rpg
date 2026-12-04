# Run with: pwsh -NoProfile -File tests/release.ps1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression

$repoRoot = Split-Path -Parent $PSScriptRoot
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$fixture = Join-Path $tempRoot ('rpg-release-test-' + [guid]::NewGuid().ToString('N'))
$fixtureRepo = Join-Path $fixture 'repo [development]'
$source = Join-Path $fixtureRepo 'RPG'
$scripts = Join-Path $fixtureRepo 'skills\release-addon\scripts'
$helper = Join-Path $scripts 'New-Release.ps1'
$toc = Join-Path $source 'RPG.toc'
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
    param([string] $Expected)
    try { & $helper | Out-Null } catch {
        Assert-True ($_.Exception.Message -like "*$Expected*") "Unexpected error: $_"
        return
    }
    throw "Expected an error containing: $Expected"
}

try {
    $null = [IO.Directory]::CreateDirectory($scripts)
    $null = [IO.Directory]::CreateDirectory((Join-Path $source 'Media'))
    Copy-Item -LiteralPath (Join-Path $repoRoot 'skills\release-addon\scripts\New-Release.ps1') -Destination $helper
    $originalToc = "## Interface: 16001`n## Version: 0.2.0-beta.1`nBuild.lua`nMain.lua`n"
    [IO.File]::WriteAllText($toc, $originalToc)
    $buildPath = Join-Path $source 'Build.lua'
    $devBuild = "local _, RPG = ...`nRPG.CommsDebug = true`n"
    [IO.File]::WriteAllText($buildPath, $devBuild)
    [IO.File]::WriteAllText((Join-Path $source 'Main.lua'), '-- UTF-8: Hello, 世界!')
    [IO.File]::WriteAllBytes((Join-Path $source 'Media\asset.bin'), [byte[]]@(0, 255, 1, 128))
    [IO.File]::WriteAllText((Join-Path $fixtureRepo 'private-settings.txt'), 'never package this')

    Push-Location $fixture
    try {
        $result = & $helper | ConvertFrom-Json
        Assert-True ($result.Version -eq '0.2.0-beta.1') 'Version did not come from the TOC.'
        Assert-True ($result.ArchivePath -eq (Join-Path $fixtureRepo 'dist\RPG-Phrasebooks-0.2.0-beta.1.zip')) 'Unexpected archive path.'
        Assert-True ($result.FileCount -eq 4) 'Source file count does not match.'
        $stream = [IO.File]::OpenRead($result.ArchivePath)
        $archive = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Read)
        try {
            $names = @($archive.Entries | ForEach-Object { $_.FullName })
            Assert-True ($names.Count -eq 4 -and $names -contains 'RPG/RPG.toc' -and $names -contains 'RPG/Build.lua' -and
                $names -contains 'RPG/Main.lua' -and $names -contains 'RPG/Media/asset.bin') 'Unexpected archive layout.'
            foreach ($entry in $archive.Entries) {
                $input = $entry.Open()
                $buffer = [IO.MemoryStream]::new()
                try {
                    $input.CopyTo($buffer)
                    $expected = [IO.File]::ReadAllBytes((Join-Path $fixtureRepo $entry.FullName))
                    if ($entry.FullName -ceq 'RPG/Build.lua') {
                        $expected = [Text.Encoding]::UTF8.GetBytes("local _, RPG = ...`nRPG.CommsDebug = false`n")
                    }
                    Assert-True ([Convert]::ToBase64String($buffer.ToArray()) -ceq [Convert]::ToBase64String($expected)) 'Archived file bytes changed.'
                } finally { $buffer.Dispose(); $input.Dispose() }
            }
        } finally { $archive.Dispose(); $stream.Dispose() }
        Assert-True ([IO.File]::ReadAllText($buildPath) -ceq $devBuild) 'Packaging changed the development debug flag.'
        Pass 'ZIP contains only RPG/, with comms debugging off while the development source stays on'

        $firstHash = $result.SHA256
        $again = & $helper | ConvertFrom-Json
        Assert-True ($again.SHA256 -eq $firstHash) 'Unchanged source produced different archive bytes.'
        [IO.File]::WriteAllText((Join-Path $source 'Main.lua'), '-- changed')
        $changed = & $helper | ConvertFrom-Json
        Assert-True ($changed.SHA256 -ne $firstHash) 'Rebuilding retained stale source.'
        Assert-True ((Get-Content -LiteralPath $toc -Raw) -ceq $originalToc) 'Packaging changed the version.'
        Pass 'repeated builds are reproducible and changed source replaces the local ZIP without changing the TOC'

        $archiveHash = $changed.SHA256
        foreach ($case in @(
            @{ Text = "## Version: ../escape`nMain.lua"; Error = 'filename-safe version' },
            @{ Text = "## Interface: 16001`nMain.lua"; Error = 'exactly one' },
            @{ Text = "## Version: 0.2.0`n## Version: 0.3.0`nMain.lua"; Error = 'exactly one' },
            @{ Text = "## Version: 0.2.0-beta.1`nmissing.lua"; Error = 'Missing TOC' },
            @{ Text = "## Version: 0.2.0-beta.1`n../private-settings.txt"; Error = 'outside RPG/' }
        )) {
            [IO.File]::WriteAllText($toc, $case.Text)
            Assert-Throws $case.Error
            Assert-True ((Get-FileHash -LiteralPath $changed.ArchivePath -Algorithm SHA256).Hash -eq $archiveHash) 'Failed validation damaged the prior ZIP.'
        }
        Assert-True (@(Get-ChildItem -LiteralPath (Join-Path $fixtureRepo 'dist') -Force).Count -eq 1) 'Temporary artifacts survived.'
        Pass 'invalid versions and missing or escaping TOC references fail without damaging the existing ZIP'

        [IO.File]::WriteAllText($toc, $originalToc)
        [IO.File]::WriteAllText($buildPath, 'RPG.CommsDebug = "true"')
        Assert-Throws 'exactly one RPG.CommsDebug flag'
        Assert-True ((Get-FileHash -LiteralPath $changed.ArchivePath -Algorithm SHA256).Hash -eq $archiveHash) 'An invalid debug flag damaged the existing ZIP.'
        Pass 'an invalid build configuration cannot produce a release with debugging accidentally enabled'
    } finally { Pop-Location }
} finally {
    # Recursive cleanup is limited to this test's unique temporary fixture.
    $resolvedFixture = [IO.Path]::GetFullPath($fixture)
    if (-not $resolvedFixture.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase) -or
        (Split-Path -Leaf $resolvedFixture) -notlike 'rpg-release-test-*') {
        throw "Refusing cleanup outside the temporary test fixture: $resolvedFixture"
    }
    if (Test-Path -LiteralPath $resolvedFixture) { Remove-Item -LiteralPath $resolvedFixture -Recurse -Force }
}
Write-Output "$passed release tests passed."
