# Gamemode

GamemodeServer loads gamemodes from this folder: one ModuleScript per mode,
returning `{ Name = "...", Start = function() end, Stop = function() end }`
and optionally `Status = function() return ... end` for the debug HUD.

`mp_gamemode` names the module to boot (default `"Custom"`). Drop
`<Name>.luau` files here and Rojo builds them in as ModuleScripts.

This README is here so the folder exists: Rojo ignores `.md` files, and
GamemodeServer waits on `Glacier1.Gamemode` with no timeout.
