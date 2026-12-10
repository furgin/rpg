local _, RPG = ...

-- The release packager disables this flag in the ZIP; local installs keep it on.
RPG.CommsDebug = true

-- Refresh this player-facing line for each release; startup adds the version.
RPG.ReleaseSummary = "New: exchange greetings, goodbyes, thanks and congratulations with other RPG users. Reply automatically or choose a line! /rpg to configure."
