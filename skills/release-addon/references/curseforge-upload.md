# Upload to CurseForge

Use this workflow only when the user requests a CurseForge upload. The configured
project ID is **1846480**. Authentication uses **CURSEFORGE_API_KEY** from the
process environment, falling back to the repository's ignored `.env` file. The
helper reads dotenv values literally; do not source the file or print the token.

The [official Upload API](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api)
accepts the ZIP and JSON metadata as multipart form data, authenticated by the
`X-Api-Token` header. Supported game-version names can be supplied directly;
the helper defaults to Forever **1.60.1**.

## Prepare the upload

For a new release, finish the main skill's validation, release commit, ZIP and
tag steps first. An upload-only request for an already prepared release should
reuse its existing artifact, version and tag rather than creating a new release.
Check that the artifact SHA-256 agrees with the release tag's recorded artifact
hash. Do not rebuild an old tagged release from a newer working tree.

Write that release's changelog from the main skill to an ignored file such as
`dist/changelog-<version>.md`. Use the exact version and changes being uploaded.
Use the requested release type; otherwise use `release` for stable versions,
`alpha` for an explicitly alpha prerelease, and `beta` for other prereleases.

Run the helper with PowerShell 7, substituting the prepared release's version
and SHA-256:

```powershell
pwsh -NoProfile -File skills/release-addon/scripts/Publish-CurseForge.ps1 -ArchivePath 'dist/RPG-Phrasebooks-<version>.zip' -ChangelogPath 'dist/changelog-<version>.md' -ExpectedSHA256 '<sha256>' -ReleaseType release
```

The default **Plan** mode makes no network requests and does not need a token.
Review its project ID, packaged version, ZIP hash, changelog, game versions and
release type. It refuses a mismatched hash, empty changelog, or ZIP containing
files outside `RPG/`. These checks do not validate account access or the project
ID against CurseForge.

The helper defaults to project **1846480**. Supply `-ProjectId` or
`-GameVersionNames` only when the user specifies a different target. Use
`-ManualRelease` when the user wants to hold the uploaded file for manual release
after approval; otherwise CurseForge's usual release process applies.

## Upload the prepared artifact

For the user's requested upload, repeat the same command with **-Mode Upload**.
The helper sends one request to the WoW CurseForge upload endpoint. It reads
the token internally, keeps it out of URLs and output, and disables redirects
and automatic retries. Do not pass the secret on the command line.

A successful response reports **Status: Uploaded** and **FileId**. Report the
project ID, release version, archive hash and returned file ID. Upload success
does not mean CurseForge has approved the file for distribution yet.

On an error or missing file ID, stop and report it. A failed or timed-out request
may already have created a file: inspect the project's files before deciding
whether another upload is needed. Do not automatically retry a POST. Uploading
does not push Git commits or tags.

Run `npm run test:release` after changing the helper. Its upload checks intercept
HTTP requests and use fixture credentials; they never publish a file.
