# Gamemode

GamemodeServer loads gamemodes from this folder: one ModuleScript per mode,
returning `{ Name = "...", Start = function() end, Stop = function() end }`
and optionally `Status = function() return ... end` for the debug HUD.

`mp_gamemode` names the module to boot (default `"Custom"`). Drop
`<Name>.luau` files here and Rojo builds them in as ModuleScripts.

Shipped here:

- **Custom** -- the default. Free play for building and testing: join
  screen, Resume to spawn, join screen again after death. No rounds.
- **GunGame** -- the gun-game ladder with rounds. Runs only when asked:
  `gamemode GunGame`, or a script setting it through GamemodeServer.

`mp_gamemode` stays `Custom` unless a developer's script or the `gamemode`
command changes it. If your place has its own Custom, it replaces this one.
