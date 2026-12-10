---
name: release-addon
description: Prepare and tag RPG Phrasebooks releases, build CurseForge ZIPs, write release changelogs, and upload prepared releases to CurseForge when requested.
---

# Release RPG Phrasebooks

Complete a release locally: choose its version, draft its changelog message and
startup summary, commit the intended release, build the CurseForge artifact,
and create an annotated `v<version>` Git tag.
Uploading to CurseForge and pushing commits or tags require a separate request.
For a requested upload, follow [Upload to CurseForge](references/curseforge-upload.md).
An ordinary release request still finishes locally. Adding upload support or
configuring credentials does not itself request a release or upload.
Use the repository's `RPG/` source, not the installed game copy.

For an explicit ZIP-only or rebuild request, use Build ZIP without bumping,
committing, or tagging. An ordinary release request includes version selection
and tagging; do not silently treat it as ZIP-only packaging.

For a changelog-only request, use the requested release's tag and the Changelog
message section, then return the entry. Updating this skill or writing notes for
an existing release does not start a release or change its version, ZIP, or tag.

## Inspect and select the version

1. Confirm this directory is the Git repository root with a valid `HEAD`. Inspect
   `git status --short` and the index. If history is missing, report that a tagged
   release needs an initialized repository with a commit; do not initialize one
   merely to work around missing history.
2. Inspect local tags, including recent tags and those reachable from `HEAD`:

   ```powershell
   git tag --list --sort=-creatordate
   git tag --merged HEAD
   ```

   Accept SemVer release tags with or without a leading `v`, including prerelease
   and build labels. Ignore unrelated names. Choose the highest SemVer reachable
   from `HEAD` as the last release on this branch. Compare parsed SemVer, not names
   alphabetically or tag dates: `0.10.0` follows `0.9.9`, and `1.0.0` follows
   `1.0.0-rc.1`. Build metadata does not change precedence; break ties with the tag
   nearest `HEAD`. Tags on unmerged branches are not a baseline.
3. If the user supplied a version, use it after removing an optional leading `v`.
   Require valid SemVer. Check all local tags, including other branches, for an
   already-used version; never replace or move an existing release tag.
4. Without an explicit version, review commit messages **and the actual diff**
   since the last release, including intended uncommitted changes and new files:

   ```powershell
   git log <last-tag>..HEAD --oneline
   git diff <last-tag> -- RPG/ tests/ README.md docs/ PHRASEBOOK_AGENT_GUIDE.md package.json package-lock.json
   ```

   Choose the highest applicable bump:

   | Bump | Changes since the last release | Example from 1.2.3 |
   | --- | --- | --- |
   | Major | Incompatible user-facing changes: removed commands, incompatible imports, or saved-data changes without a preserving migration | 2.0.0 |
   | Minor | Backward-compatible features: new phrasebook options, target conditions, commands, or editor functionality | 1.3.0 |
   | Patch | Compatible fixes, performance improvements, refactoring, documentation, or packaging maintenance | 1.2.4 |

   Apply these rules to `0.x` too. Reset lower components for a major or minor
   bump. For a prerelease baseline, promote its core to stable when completing
   that release; increment the core if changes require a higher major or minor.
   Automatic versions are stable releases without build metadata. State the
   baseline, chosen bump, and reason, then proceed without asking the user to
   choose a version.
5. With no reachable SemVer tags, use the valid current `RPG/RPG.toc` version for
   the first release and review the whole source. Explain that no prior tagged
   release exists. If that version is used on another branch, choose a new unused
   version from the release history instead. With a prior release and no new
   changes, report that there is nothing new rather than fabricating an automatic
   empty release.

## Changelog message

Write a Markdown changelog message for every released version, ready to paste
into CurseForge's Changelog field. Start with the version, followed by concise
bullets describing changes that affect players. Group additions, fixes, and
breaking changes when that helps; omit empty categories. Include required user
actions or compatibility changes when applicable, and distinguish verified
behavior from anything still requiring an in-game check.

Use the same reviewed changes that informed the version bump. Describe the
resulting behavior, rather than copying commit subjects or listing internal
files, tests, hashes, and development tooling. For the first release, label it
"Initial release" and summarize its supported game version and main features.

For an existing release, inspect its tagged source and documentation and compare
the previous release tag to the requested tag. Exclude changes made after that
tag, even if the working tree or HEAD contains newer features. With no previous
tag, summarize the initial tagged feature set.

If the repository already maintains a changelog file, update its version entry
before the release commit. Otherwise provide the message in the final response;
a new changelog file is not required. A changelog-only request returns the entry
without building an archive, committing, tagging, or publishing.

## Startup summary

For each new release, update `RPG.ReleaseSummary` in `RPG/Build.lua` with one
short, player-facing line describing the main changes since the previous release.
Use the same reviewed changes as the changelog; summarize fixes when there are
no new features. Include `/rpg` when it helps players find the settings. The
startup banner supplies the version, so do not repeat it in the summary.

Example: `New: exchange greetings, goodbyes, thanks and congratulations with
other RPG users. Reply automatically or choose a line! /rpg to configure.`

The summary is appended to the private startup version line only the first time
that account runs each version. `RPGPhrasebooksDB.seenReleaseSummaries` tracks
shown versions across reloads, client restarts, and characters; keep this history
when releasing. Subsequent startups still show the version alone. ZIP-only and
changelog-only requests preserve the existing summary and version.

## Prepare and commit

- Update `## Version:` in `RPG/RPG.toc`, root `version` in `package.json`, and
  root `version` plus `packages[""].version` in `package-lock.json` to the selected
  version. Keep dependency versions unchanged. These version fields must agree.
- Update the startup summary above before testing and include `RPG/Build.lua`
  among the intended release files.
- Run `npm test` from the repository root unless it already passed for these exact
  release contents. Install development dependencies with `npm install` if needed.
  Resolve failures before packaging or tagging. When release tooling changed,
  also run `npm run test:release`.
- Review and commit intended release source and metadata locally, for example
  `Release v0.2.0`. Stage explicit paths and commit only those paths, preserving
  unrelated edits and previously staged work. Use `git add -- <release-files>`
  followed by `git commit --only -m "Release v<version>" -- <release-files>`.
  Do not use `git add .`, discard edits, or amend an existing commit.
- Every file under `RPG/` must belong to the release commit, since the packager
  includes all files, including hidden ones. Review and commit intended new source;
  move development artifacts outside `RPG/` without discarding user work.
  `git ls-files --others -- RPG/` must return no paths. Omit `--exclude-standard`
  so ignored files are detected too.
- If commit hooks change release contents, rerun affected checks and commit the
  final tested contents before building. A retry can reuse an existing correct
  release commit; an empty commit just for the version label is unnecessary.

## Build ZIP

Run the helper (paths resolve relative to its script, independently of the
current working directory):

```powershell
pwsh -NoProfile -File skills/release-addon/scripts/New-Release.ps1
```

It reads `RPG/RPG.toc` and creates `dist/RPG-Phrasebooks-<version>.zip` with a single
`RPG/` root and all source files. Repository tools, skills, tests, `node_modules`,
artwork outside `RPG/`, and game saved variables stay outside the archive. The
packager sets `RPG.CommsDebug = false` in the ZIP's `RPG/Build.lua`; the development
source keeps its debug flag enabled. It checks TOC references and verifies every
archive entry against the expected release bytes, including that flag change,
before replacing an existing ZIP for that version. All other source bytes are
preserved. The helper itself does not change versions, commit, or tag.

The JSON result contains `Version`, `ArchivePath`, `SHA256`, `FileCount`, and
`Files`. Retain it for the tag annotation and final report. For ZIP-only requests,
run `npm test` first and finish here without Git mutations.

## Tag the release

After tests and packaging succeed, confirm the built version equals the selected
version and the source still matches the release commit:

```powershell
git diff --exit-code HEAD -- RPG/ package.json package-lock.json
git ls-files --others -- RPG/
```

Require a successful diff and no untracked paths. If release source changed since
the build, repeat the affected checks and rebuild before tagging. Confirm that
the selected tag is still unused, then create an annotated tag at the exact
release commit; substitute the selected version and the helper's SHA-256:

```powershell
git tag -a "v<version>" -m "RPG Phrasebooks <version>" -m "Artifact SHA256: <SHA256>" HEAD
git rev-parse HEAD
git rev-parse "v<version>^{commit}"
```

Check every command's exit code. Both commit IDs must match. On a failed test,
build, commit, or tag command, stop that release sequence and report the failure
and any completed steps; never force or delete a tag to retry. Do not claim a
tagged release when only the ZIP or commit succeeded.

Report the version, previous tag and bump reason (or explicit version), local tag
and commit, test results, and a link to the ZIP with its SHA-256. Include the
versioned changelog message as ready-to-paste Markdown in the final response.
State that the artifact and tag were created locally. Packaging and automated
tests do not establish in-game behavior.
