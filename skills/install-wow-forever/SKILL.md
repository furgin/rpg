---
name: install-wow-forever
description: Check, install, or update this repository's RPG development add-on in the local World of Warcraft Forever client. Use for deployment requests or to determine whether local add-on changes need installation.
---

# Install RPG in WoW Forever

Use [scripts/Install-Addon.ps1](scripts/Install-Addon.ps1). It resolves the source
`RPG/` relative to its own location, so it works from any current directory.
Run the following commands from the repository root, using `pwsh` or Windows
PowerShell (`powershell.exe`).

## Check installation

```powershell
pwsh -NoProfile -File skills/install-wow-forever/scripts/Install-Addon.ps1
```

The default mode is read-only. The helper discovers `_forever_` clients with a
`Wow.exe` in common World of Warcraft locations on local drives. On this machine,
the client was found at
`C:\Program Files (x86)\World of Warcraft\_forever_`.

Use `-ClientPath` to select a particular `_forever_` directory or its parent
World of Warcraft directory. Alternatively, set `WOW_FOREVER_PATH` for the
current shell. An explicit path takes precedence over the environment variable;
either overrides automatic discovery. Do not choose another game flavor.

```powershell
pwsh -NoProfile -File skills/install-wow-forever/scripts/Install-Addon.ps1 -ClientPath 'C:\Program Files (x86)\World of Warcraft\_forever_'
```

Interpret the JSON result:

| Status | Meaning / next action |
| --- | --- |
| `Current` | Every source file matches by SHA-256 and no extra installed files exist. No install is needed. |
| `Missing` | The `RPG` add-on directory is absent. Install if requested. |
| `Outdated` | Files are missing, changed, or left over from a previous installation. Update if requested. |
| `ClientNotFound` | No client was discovered. Find its location or ask for it; do not create a game installation. |
| `MultipleClients` | Use the listed candidates and select the user's intended client with `-ClientPath`. |

`InstallationNeeded` is true for `Missing` and `Outdated`, false for `Current`,
and null when the client cannot be selected. Check file contents even if the
`.toc` version is unchanged. For a status-only request, report the result and stop.

## Install or update

When the user requests installation or deployment, check first, then run
`-Mode Install` against the same resolved client if needed:

```powershell
pwsh -NoProfile -File skills/install-wow-forever/scripts/Install-Addon.ps1 -Mode Install -ClientPath 'C:\Program Files (x86)\World of Warcraft\_forever_'
```

The helper replaces only `<client>\Interface\AddOns\RPG` with the repository's
`RPG/` tree, including removing obsolete add-on files. It preserves other add-ons
and `WTF` (including the user's saved `RPGPhrasebooksDB`). It validates the client
and refuses overlapping source/destination paths and symlinks or junctions in
the source or destination paths. It verifies the result with hashes and reports
`Action: Installed`, `Updated`, or `None`. A current installation is left alone.

Run within the environment's filesystem permissions. If a write is denied, report
the destination and the error; do not retry through another shell or copy tool.

After a first installation, tell the user to restart WoW and enable **RPG
Phrasebooks** in the AddOns list. After an update, use `/reload`. The UI opens with
`/rpg`. Hash verification confirms deployment; in-game behavior still requires
the [in-game checks](../../docs/DEVELOPMENT.md#in-game-verification).
