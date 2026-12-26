# Saves: what is kept between sessions

Glacier keeps two kinds of save in Roblox's DataStore (`SaveServer`):

| Save | One per | Holds |
|------|---------|-------|
| **Player** | player | their engine settings (`settings`: client cvars and key binds), their credits, rank and what they bought (`career`: docs/CAREER.md) and their guns' XP (`weaponXP`: docs/WEAPON_LEVELS.md), both for the whole game, and each pack's own section |
| **World** | world (`sv_save_world`) | the map's saved props (`props`: doors left open, switches left off), and each pack's own section |

A save is a table of **sections**. A pack takes its own by name and changes
it in place; the engine writes the whole save:

- **when it loads** (a player joining; the server starting),
- **every `sv_save_interval` seconds** (180),
- **when a player leaves**, and **at shutdown**.

Just before each write the `Saving` signal fires, so a pack can copy into
its section whatever it keeps elsewhere.

## Settings

Every player's settings and key binds come back when they rejoin. A
couple of seconds after any change (a slider, a bind, a cvar typed in the
console), the client sends what is not at its default. Only the player's
own `cl_` style cvars are kept, never a server or cheat one.
`cl_save_settings 0` stops sending.

The settings menu's footer says which of these is true right now (saved,
saving, this session only, off), and its Changes page says why. That comes
from `SettingsSave.Status()` on the client: `state` is `loading`,
`unavailable`, `pending` or `saved`, and `store` is what the server said it
keeps them in (`datastore`, `memory` or `off`).

## Saving from a pack

```lua
-- server, in a pack's System
local G = ctx.Glacier

G.On("SaveLoaded", function(plr)          -- plr nil: the world's
	if plr then
		local mine = G.PlayerSave(plr, "MyPack")
		mine.coins = mine.coins or 0
	end
end)

G.On("Saving", function(plr, why)         -- why: auto, leave, shutdown, manual
	if plr then
		G.PlayerSave(plr, "MyPack").coins = coinsOf(plr)
	end
end)
```

| Function | |
|----------|---|
| `G.PlayerSave(plr, name)` | their section, or nil until their save has loaded |
| `G.AwaitPlayerSave(plr, name, seconds)` | the same, waiting for it |
| `G.WorldSave(name)` / `G.AwaitWorldSave(name, seconds)` | the world's section |
| `G.SaveNow(plr?)` | write one player's now, or everything |
| `G.IsSaving(plr?)` | is it being kept (the world's with no player) |

**Plain values only**: strings, numbers, booleans and tables of them. A
Vector3, CFrame or Instance cannot be saved; write it as numbers
(`{ cf:GetComponents() }`). Anything else is dropped, with one warning
saying where it was.

## One server at a time

Each save carries a **lock**: which server holds it, and when it last
wrote. So:

- A player who joins while their last server is still saving them waits
  for it (up to about 30 seconds), then takes over.
- A lock that has not been refreshed for 15 minutes belonged to a server
  that crashed, and is taken over.
- A server that finds its lock taken stops writing that save, rather than
  write an older copy over a newer one.
- A world already open on another running server is not opened: this
  server plays it fresh and unsaved, and says so in the output.

If a player's save cannot be read at all (the DataStore is down), they
play unsaved and are told; their real save is not overwritten.

## Starting again

**Account Reset** (Barracks, docs/CAREER.md) empties a player's save, every
pack's section with it, writes that at once and sends them out. What anything
still puts in their sections until they have left is thrown away.

## Changing someone's save

The mod menu's **DATA** page (DataServer, `GlacierModules/DataEdit`), for the
experience's developers alone: the ids in `OnlyFor.DEVELOPERS`. The server
looks at who is asking on every message, whatever level of the mod menu they
have; being host or an admin does not do it.

`DATA > player >` Rank, Prestige, XP, Credits, Essence, Cards, Weapons, Camos,
Weapon Levels, Clan Tag. The player is you, anyone here, or anyone by user name
or user id (**Someone Else...**).

| Where they are | What happens |
|---|---|
| on this server | changed at once, on their screen too, and written 2 seconds after the last change |
| on another server | that server is told (MessagingService) and does the same; no answer in 8 seconds: the page says so, and nothing has changed |
| not playing | their save is changed where it lies |
| never played | refused: there is no save to change |

A value stays within what the game allows (no rank past the last, no negative
credits, no card nobody made). Each change is printed in the server's log with
who made it. On a live server with cheats on, where a career is a copy
that is not kept, it goes on both the copy and the save.

In Studio this is the real store only with API access on (below); without it,
it is the session's own.

## The world's key

`sv_save_world`:

| Value | World |
|-------|-------|
| `host` (default) | **the host's own world**: each player who hosts has one, as in a survival game |
| `auto` | a private server's own world; otherwise the place's one world |
| `off` | nothing is saved for the world |
| anything else | a world of that name |

**Whose world, with `host`**: a private server's owner's, from the start.
Otherwise the session's host (`Glacier.Host()`: a listed admin, or in
Studio the first player in), or -- with no host named a few seconds after
the first player arrives -- that first player. It is decided once: if they
leave, the server keeps playing (and saving) their world until it closes;
a new host does not swap the world out. `Glacier.WorldOwner()` is the
owner's UserId, `save_status` names them, and workspace's
`GlacierWorldOwner` attribute holds it for the HUD.

Two servers cannot hold one world at once: a host whose world is still
open on another server plays fresh and unsaved here, and is told.

**Admins** the host makes (`admin <name>`) are kept in the world's
`admins` section: an admin of that host's world, from the moment they
join. `Glacier.WipeWorldSave({ admins = true })` drops every other section
(a pack clears what it holds in memory first; `Glacier.SaveNow()` makes it
stick); Entropy Station's Wipe button does this. `Glacier.SaveStatus()`
says how saving is going (mode, whether the world is held here, when it
last saved).

## Studio

DataStores need **Game Settings > Security > Enable Studio Access to API
Services**. Without it, saves are kept in memory for the session: every
system works, nothing is written, and one warning says so.

## Console

| Command | |
|---------|---|
| `save_status` | the store, the world, and your own save: kept or not, when last written, its sections |
| `save_now` | write everyone's and the world's now |
| `save_wipe_me` | forget your own save (cheat) |
