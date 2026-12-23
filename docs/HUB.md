# The hub: main menu, matches, classes

Join the game and you are on the main menu. From it you go into
**multiplayer** or **zombies**, on official servers or in a game of your
own, and leaving a match brings you back.

```
MAIN MENU ─┬─ MULTIPLAYER ─┬─ QUICK PLAY, or one of the five modes   official
           │               ├─ SERVER BROWSER                         both
           │               └─ CUSTOM GAME   mode, map, packs, rules  yours
           ├─ ZOMBIES ─────┬─ FIND A GAME   tick the maps first      official
           │  (its own     ├─ SERVER BROWSER                         both
           │   main menu)  └─ CUSTOM GAME   map, add-on packs        yours
           ├─ CLASSES      five of your own, the same in both
           └─ GUNSMITH, OPTIONS, QUIT
```

Levels, unlocks, gun presets and classes are one save for the whole game:
a gun levelled in Zombies is as far along in Team Deathmatch.

**Try it in Studio:** press Play. There are no other servers there, so
whatever you pick is played in the server you are in, and LEAVE MATCH puts
you back on the menu. Finding, joining and the server browser only work in
the published game.

## What each server is

Every server knows what it is from its first line (`HubRole`):

| | |
|---|---|
| **hub** | a public server: the main menu, nobody in the world. Players are only passing through |
| **match** | a server the hub made (a reserved one). It looks up what it is to play, installs those packs, loads the map and starts the mode |
| **open** | Studio, a private server somebody owns, or a place with the hub off: the map and mode the place is set to, as Glacier has always run |

`sv_hub` decides whether the place has a hub: `auto` (the default), `on` or
`off`. **`auto` turns it off when the place plays something of its own**:
`mp_gamemode` set, or a pack that brings a game mode ticked to load at Play
(Dev Tools > Packs > Autoload). So for the hub, **leave Zombies and
Multiplayer unticked**: a match installs what it needs.

`ReplicatedStorage`'s `GlacierRole` attribute says which it is, as
`Glacier.ServerRole()` does.

## Finding, or making, a server

Pick a mode and you are sent to the fullest official server of it that has
a seat, on a map you ticked, and is not too far on. If there is none, a new
one is made, on one of those maps, and the next person looking finds it.
Two people looking at the same moment do not make two: one hub at a time
makes a server for a list. A seat is kept for you while you are on your way
(40 seconds), a friend's too.

A match says how it is doing every 20 seconds, and at once when somebody
comes or goes. One that has gone quiet drops off the list in 75. When the
last player leaves it closes, as any Roblox server does.

The **server browser** shows official and custom games with their map, what
they are doing (`ROUND 6`, `34 - 28`) and how full they are. One too far on
to be sent to can still be joined from there.

**Custom games.** Whoever makes one is its host, and an admin in it:

| | Multiplayer | Zombies |
|---|---|---|
| Maps | any with what the mode needs | any with zombie spawns |
| Packs | any there are | only ones that add to a game (maps, guns, camos), not games of their own |
| Rules | on the page: score, time, respawns... | in the lobby, as ever |
| Who can join | everyone, friends, nobody | the same |

If the host goes, somebody else hosts. A custom game uses its host's world
save; official ones have none. If cheats are switched on (`sv_cheats`),
weapon XP earned from then on in that server is not saved.

It is all kept in MemoryStores (`GlacierHubSetups`, `GlacierHub_<list>`,
`GlacierHubLocks`), which need nothing set up. `HubLogic` has the rules
(who is sent where, who has a seat) in plain Lua, tested by
`tools/test_hub.lua`; `HubServer` does the talking.

## Classes

CLASSES on the main menu, in the Zombies lobby and in a match: five kits,
each a primary, a secondary, a blade and a grenade, with a name picked from
a list. The guns come as you set them up in the gunsmith.

Every weapon loaded can go in one, by its module:

| Field | |
|---|---|
| `slot = "primary"`, `"secondary"`, `"melee"` | the part it goes in. A gun with none goes by its `ammoType`: a pistol is a secondary |
| `throwable` | a grenade |
| `loadout = false` | never offered |
| `loadout = "primary"` (or another part) | offered there, whatever its slot |

`sv_class_banned` (`Railgun, hellock`) is what nobody starts with; it can
still be found, bought or given. A class keeps what you picked even where a
server does not have it: there you get the closest it has.

- **Multiplayer:** the class you have chosen at every spawn. Change it from
  the menu whenever you like; it is yours from the next spawn.
- **Zombies:** at the start of each life, what `sv_zombies_class` allows
  (the lobby's **Starting Class**): `sidearm`, the secondary, blade and
  grenades you picked; `all`, the primary too; `pistol`, none of it. A part
  you never picked is the map's own (the M1911, the map's knife).

A mode gives one with `Glacier.GiveClass(plr, opts)`, and looks at one with
`Glacier.PlayerClass(plr)`; `Glacier.OpenClasses(theme)` opens the editor
from any menu (server: `LoadoutServer`; the rules: `Loadouts`, tested by
`tools/test_loadouts.lua`).

## The Multiplayer pack

`src/ServerStorage/Packs/Multiplayer`: five modes and two maps.

| Mode | | Wins at |
|---|---|---|
| Team Deathmatch | every kill is a point | 75, or 10 minutes |
| Free for All | the same, on your own (8 players) | 30, or 10 minutes |
| Hardpoint | one zone at a time, a point a second for the side alone in it; it moves every minute | 250, or 8 minutes |
| Domination | three flags: stand by one to take it. A point for each every 5 seconds | 200, or 15 minutes |
| Search and Destroy | one life a round; plant the bomb or stop it. Sides change every 3 rounds | 4 rounds |

A match waits for two players (one, in Studio or somebody's own game),
counts down with everyone held at their spawn, plays, shows who won, and
goes on to another map. Sides are kept even. Health comes back after 5
seconds unhurt.

`gamemode Hardpoint` starts one by hand, and the mod menu has a Multiplayer
page (`mp_match_restart`, `mp_match_end`, `mp_match_score CT 10`).

| Cvar | Default | |
|---|---|---|
| `mp_scorelimit` | 0 | what wins (rounds, in Search and Destroy); 0: the mode's own |
| `mp_timelimit` | -1 | minutes (a round's, in rounds); 0: no clock, -1: the mode's own |
| `mp_respawndelay` | -1 | seconds before you are back; -1: the mode's own |
| `mp_minPlayers` | 2 | how many it waits for |
| `mp_countdown` | 8 | seconds held at the spawn first |
| `mp_spawnshield` | 1.5 | seconds nothing hurts you after spawning, or until you fire |
| `mp_regen` | 5 | seconds unhurt before health comes back; 0: it does not |
| `mp_hardpoint_time` | 60 | seconds before the hardpoint moves |
| `mp_flagtime` | 8 | seconds one person takes to take a flag |
| `mp_planttime`, `mp_defusetime` | 5, 7 | seconds holding use |
| `mp_bombtimer` | 45 | seconds from planted to bang |

## Maps for it: Dev Tools > Hooks > Multiplayer

1. **Create map** makes `MP_<name>` in the pack, open to edit. Build it. Or
   open one you have (Dev Tools > Maps).
2. **Fill in what is missing** measures its floor and puts down whatever
   it has none of: both sides' spawns at opposite ends, spawns for Free for
   All, five hardpoints, three flags, two bomb sites, and a death barrier
   under it all. What is there already stays. Ctrl+Z takes it back.
3. Move what you like. **Markers** outlines and names it all in the view;
   the buttons put down one more where the camera looks.
4. **Check this map** says which modes it can be played in and what is
   wrong (a spawn in a wall, one the other side can see, a ramp without the
   `slope` tag, which nobody can walk up), with each thing to select.
5. **About it:** its name, the two sides' names, its pictures, and whether
   official servers play it.

Or tag parts by hand:

| Tag | | Attributes |
|---|---|---|
| `spawn_CT`, `spawn_T` | where each side comes in | |
| `spawn_FFA` | Free for All's | |
| `spawn_any` | anyone's, where a side has none | |
| `mp_hardpoint` | a block as big as the zone, its bottom on the floor | `Order` |
| `mp_flag` | the same, for a flag | `Letter` |
| `mp_bombsite` | the thing to blow up. Nearer the `spawn_CT` side, which defends | `Site` |

And on the map itself: `DisplayName`, `TeamCT` and `TeamT` (the sides'
names), `MapImage` and `MapTopDown` (image ids), and `HubOfficial` (false:
custom games only).

**Official servers play** the maps in the Multiplayer or Zombies pack
itself and the place's own (`ReplicatedStorage.Maps`), unless `HubOfficial`
is false or the map is only for some players. A map from any other pack is
for custom games.

The two maps are made by `tools/build_mp_maps.py`, checked by
`tools/check_mp_maps.py` (every place reached on foot, no spawn in sight of
the other side), and drawn by `tools/art/map_render.py` and
`tools/art/mp_topdown.py` (`art/maps/`).

## A pack's modes on the menu

`Hub` in a pack's PackInfo:

```lua
Hub = {
	Game = "mp",                       -- MULTIPLAYER; "zm": ZOMBIES
	Modes = {
		{ Mode = "Infection",          -- its module in Gamemodes
			Name = "Infection", Desc = "One of you has it.",
			Max = 12, Min = 2,
			Needs = { "spawn_any" },   -- tags a map must have; a list inside: any of them
			Official = false,          -- only in custom games
			Rules = { { Key = "mp_timelimit", Label = "Time limit", Choices = { 5, 10 }, Default = 5, Fmt = "%g min" } } },
	},
},
```

`Rules` are cvars, set for the match and put back after it. `AddOn = true`
in PackInfo offers a pack in Zombies' custom games even though it has
systems of its own.

The mode can ask what it is part of, and say how it is going:

```lua
local match = Glacier.Match()          -- nil: not started from the hub
if match and match.kind == "official" then ... end
Glacier.MatchStatus({ text = "ROUND 6", late = true })  -- late: nobody new is sent here
Glacier.MatchMaps()                    -- the maps it can go on to
Glacier.LeaveMatch({ plr }, "Why")     -- back to the main menu
```

For modes in general, not only the hub's: a Usable's `UseTeam` and
`UseWith` say who may use it (docs/PROPS.md), and a `HoldFire` modifier
keeps a player from firing.

## How it looks

The menu is `Player/FrontMenu`, drawn by `MenuScreen` in the look of
Zombies' lobby: blue ice and green light for the hub and multiplayer,
orange ice for Zombies, moving with the mouse and the music
(`MenuBackdrop`, `MenuArt`). A pack's line on it is
`Glacier.AddMenuButton`; `FrontTitle` and `FrontSubtitle` on the menu name
the game.

**Its pictures are images to upload:** `art/menu_backdrop/` (`sky`,
`ice_back`, `ice_front`, `sprites`), their ids in `MenuArt`'s `glacier`.
Until then it uses Zombies' own, tinted blue.
`tools/art/zombies_backdrop.py --look glacier` draws them.

## Not here

Parties, ranks, and bots to fill a quiet multiplayer server.
