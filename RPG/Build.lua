local _, RPG = ...

-- The release packager disables this flag in the ZIP; local installs keep it on.
RPG.CommsDebug = true

-- Refresh this player-facing line for each release; startup adds the version.
RPG.ReleaseSummary = "Use WoW macro conditions with /rpg to choose a book or switch between say and whisper. Apply now saves edits immediately."
