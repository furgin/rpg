# Repository skills

Store repository skills in `skills/<skill-name>/SKILL.md`, with supporting files
inside that skill's directory. Do not put them in `.agents/skills`,
`.codex/skills`, or the user-wide agent skills directory.

Check `skills/*/SKILL.md` for relevant workflows when working in this repository.

- [install-wow-forever](skills/install-wow-forever/SKILL.md): Check whether the
  local WoW Forever client has the current development add-on, and install or
  update it when requested. The helper defaults to a read-only check.
- [release-addon](skills/release-addon/SKILL.md): Select a SemVer version from Git
  release history and changes, update version metadata, validate and package the
  CurseForge ZIP, and create a local annotated version tag. Also supports ZIP-only
  packaging. No upload or push is performed.

The add-on source is `RPG/`. Only that directory belongs in the game's
`Interface/AddOns/RPG` directory; development tools and skills stay in this repo.
