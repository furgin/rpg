# Run with: pwsh -NoProfile -File tests/curseforge.ps1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression
$repoRoot = Split-Path -Parent $PSScriptRoot
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$fixture = Join-Path $tempRoot ('rpg-upload-test-' + [guid]::NewGuid().ToString('N'))
$scripts = Join-Path $fixture 'skills\release-addon\scripts'
$helper = Join-Path $scripts 'Publish-CurseForge.ps1'
$envPath = Join-Path $fixture '.env'
$savedToken = [Environment]::GetEnvironmentVariable('CURSEFORGE_API_KEY')
$requests = [Collections.Generic.List[object]]::new()
$passed = 0
$state = [pscustomobject]@{ Requests = $requests; FailRequest = $false; Response = [pscustomobject]@{ id = 123456 } }
$global:RPGCurseForgeTestState = $state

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
    param([scriptblock] $Action, [string] $Expected)
    try { & $Action | Out-Null } catch {
        Assert-True ($_.Exception.Message.Contains($Expected)) 'Unexpected error from upload helper.'
        return $_.Exception.Message
    }
    throw "Expected an error containing: $Expected"
}
# Intercept every request; these checks never contact CurseForge or use real credentials.
function Invoke-RestMethod {
    [CmdletBinding()]
    param($Uri, $Method, $Headers, $Form, $MaximumRedirection, $MaximumRetryCount, $TimeoutSec)
    $state = $global:RPGCurseForgeTestState
    $state.Requests.Add(@{ Uri = $Uri; Method = $Method; Headers = $Headers; Form = $Form })
    if ($MaximumRedirection -ne 0 -or $MaximumRetryCount -ne 0) { throw 'Uploads must not redirect or retry automatically.' }
    if ($state.FailRequest) { throw "Server error containing $($Headers['X-Api-Token'])" }
    return $state.Response
}

try {
    $env:CURSEFORGE_API_KEY = $null
    $null = [IO.Directory]::CreateDirectory($scripts)
    $source = Join-Path $fixture 'RPG'
    $null = [IO.Directory]::CreateDirectory($source)
    foreach ($name in @('New-Release.ps1', 'Publish-CurseForge.ps1')) {
        Copy-Item -LiteralPath (Join-Path $repoRoot "skills\release-addon\scripts\$name") -Destination $scripts
    }
    [IO.File]::WriteAllText((Join-Path $source 'RPG.toc'), "## Version: 0.2.0`nMain.lua`n")
    [IO.File]::WriteAllText((Join-Path $source 'Main.lua'), '-- fixture')
    $release = & (Join-Path $scripts 'New-Release.ps1') | ConvertFrom-Json
    $changelogPath = Join-Path $fixture 'changelog.md'
    $changelog = "## 0.2.0`n`n- A Unicode changelog: café 世界.`n"
    [IO.File]::WriteAllText($changelogPath, $changelog)
    $arguments = @{ ArchivePath = $release.ArchivePath; ChangelogPath = $changelogPath; ExpectedSHA256 = $release.SHA256 }

    $plan = & $helper @arguments | ConvertFrom-Json
    Assert-True ($plan.Status -eq 'Planned' -and $requests.Count -eq 0) 'Default mode contacted the network.'
    Assert-True ($plan.ProjectId -eq 1846480 -and $plan.Version -eq '0.2.0') 'Wrong project or packaged version.'
    Assert-True ($plan.Metadata.changelog -ceq $changelog -and $plan.Metadata.changelogType -eq 'markdown') 'Changelog changed.'
    Assert-True ($plan.Metadata.gameVersionNames.Count -eq 1 -and $plan.Metadata.gameVersionNames[0] -eq '1.60.1') 'Forever version was lost.'
    Pass 'dry run validates the ZIP and prepares complete metadata without credentials or network requests'

    [IO.File]::WriteAllText($envPath, @'
# Do not execute dotenv values.
export CURSEFORGE_API_KEY='fixture#token' # trailing comment
UNRELATED=$(throw "dotenv must not execute")
'@)
    $uploaded = & $helper @arguments -Mode Upload | ConvertFrom-Json
    $request = $requests[-1]
    Assert-True ($uploaded.Status -eq 'Uploaded' -and $uploaded.FileId -eq 123456) 'Missing confirmed upload result.'
    Assert-True ($request.Uri -ceq 'https://wow.curseforge.com/api/projects/1846480/upload-file' -and $request.Method -eq 'Post') 'Wrong endpoint or method.'
    Assert-True ($request.Headers['X-Api-Token'] -ceq 'fixture#token') 'Quoted dotenv token was not read literally.'
    Assert-True ($request.Form.file -is [IO.FileInfo] -and $request.Form.file.FullName -eq $release.ArchivePath) 'Wrong multipart file.'
    $metadata = $request.Form.metadata | ConvertFrom-Json
    Assert-True ($metadata.changelog -ceq $changelog -and $metadata.releaseType -eq 'release') 'Wrong multipart metadata.'
    Assert-True (-not ($uploaded | ConvertTo-Json -Depth 6).Contains('fixture#token')) 'Token leaked into output.'
    Pass 'upload sends the ZIP and Markdown metadata with header authentication and returns the file ID'

    $env:CURSEFORGE_API_KEY = 'environment-token'
    $custom = & $helper @arguments -Mode Upload -ProjectId 42 -ReleaseType beta -GameVersionNames @('1.60.1', '1.60.2') -ManualRelease | ConvertFrom-Json
    Assert-True ($requests[-1].Headers['X-Api-Token'] -ceq 'environment-token') 'Environment must override dotenv.'
    Assert-True ($custom.ProjectId -eq 42 -and $custom.Metadata.releaseType -eq 'beta' -and
        $custom.Metadata.gameVersionNames.Count -eq 2 -and $custom.Metadata.isMarkedForManualRelease) 'Explicit upload options were lost.'
    Pass 'environment credentials take precedence and project, version, release and manual-release options are preserved'
    $env:CURSEFORGE_API_KEY = $null

    $before = $requests.Count
    $badHash = $arguments.Clone(); $badHash.ExpectedSHA256 = '0' * 64
    $null = Assert-Throws { & $helper @badHash -Mode Upload } 'expected release SHA-256'
    [IO.File]::WriteAllText($changelogPath, '')
    $null = Assert-Throws { & $helper @arguments -Mode Upload } 'changelog must not be empty'
    [IO.File]::WriteAllText($changelogPath, $changelog)
    Assert-True ($requests.Count -eq $before) 'Invalid artifact or changelog reached the network.'
    Pass 'an altered archive and an empty changelog fail before making a request'

    $badArchivePath = Join-Path $fixture 'wrong-root.zip'
    $zip = [IO.Compression.ZipFile]::Open($badArchivePath, [IO.Compression.ZipArchiveMode]::Create)
    try {
        $null = $zip.CreateEntry('RPG/RPG.toc')
        $null = $zip.CreateEntry('private-settings.txt')
    } finally { $zip.Dispose() }
    $badArchive = $arguments.Clone()
    $badArchive.ArchivePath = $badArchivePath
    $badArchive.ExpectedSHA256 = (Get-FileHash -LiteralPath $badArchivePath -Algorithm SHA256).Hash
    $null = Assert-Throws { & $helper @badArchive -Mode Upload } 'only the RPG/'
    Assert-True ($requests.Count -eq $before) 'Invalid ZIP layout reached the network.'
    Pass 'ZIPs containing files outside the add-on root are refused'

    foreach ($entry in @('', 'CURSEFORGE_API_KEY=', 'CURSEFORGE_API_KEY="unclosed', "CURSEFORGE_API_KEY=one`nCURSEFORGE_API_KEY=two")) {
        [IO.File]::WriteAllText($envPath, $entry)
        try { & $helper @arguments -Mode Upload | Out-Null; throw 'Missing validation error.' } catch {
            Assert-True ($_.Exception.Message.Contains('CURSEFORGE_API_KEY')) 'Missing or malformed credential was accepted.'
        }
    }
    Assert-True ($requests.Count -eq $before) 'Missing or malformed credentials reached the network.'
    Pass 'missing, empty, malformed and duplicate dotenv credentials fail without displaying values'

    [IO.File]::WriteAllText($envPath, 'CURSEFORGE_API_KEY=fixture-token # comment')
    $state.FailRequest = $true
    $message = Assert-Throws { & $helper @arguments -Mode Upload } 'Check the project files before retrying'
    Assert-True (-not $message.Contains('fixture-token') -and $requests.Count -eq $before + 1) 'Failed upload leaked credentials or retried.'
    $state.FailRequest = $false
    $state.Response = [pscustomobject]@{}
    $null = Assert-Throws { & $helper @arguments -Mode Upload } 'upload status is unknown'
    Assert-True ($requests.Count -eq $before + 2) 'Unknown upload result was retried.'
    Pass 'HTTP failures redact credentials and ambiguous results stop without another upload'
} finally {
    $env:CURSEFORGE_API_KEY = $savedToken
    Remove-Variable -Name RPGCurseForgeTestState -Scope Global
    $resolvedFixture = [IO.Path]::GetFullPath($fixture)
    if (-not $resolvedFixture.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase) -or
        (Split-Path -Leaf $resolvedFixture) -notlike 'rpg-upload-test-*') {
        throw "Refusing cleanup outside the temporary test fixture: $resolvedFixture"
    }
    if (Test-Path -LiteralPath $resolvedFixture) { Remove-Item -LiteralPath $resolvedFixture -Recurse -Force }
}
Write-Output "$passed CurseForge tests passed."
