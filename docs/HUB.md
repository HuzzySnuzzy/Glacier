# The hub: main menu, matches, classes

Join the game and you are on the main menu. From it you go into
**multiplayer** or **zombies**, on official servers or in a game of your
own, and leaving a match brings you back.

```
MAIN MENU ─┬─ MULTIPLAYER ─┬─ FIND A MATCH  quick play, or a mode     official
           │               ├─ SERVER BROWSER                         both
           │               └─ CUSTOM GAME   mode, map, packs, rules  yours
           ├─ ZOMBIES ─────┬─ FIND A MATCH  pick the map             official
           │  (its own     ├─ SERVER BROWSER                         both
           │   main menu)  └─ CUSTOM GAME   map, add-on packs        yours
           ├─ CLASSES      five of your own, the same in both
           ├─ STORE        weapons and camos, for credits
           ├─ BARRACKS     rank, prestige, clan tag, account reset
           ├─ FRIENDS      who is online, join or invite them, your party (F)
           └─ GUNSMITH, OPTIONS, QUIT
```

Credits, ranks, levels, unlocks, gun presets and classes are one save for
the whole game: a gun levelled in Zombies is as far along in Team Deathmatch,
and one bought there is yours here ([CAREER.md](CAREER.md)).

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
(Dev Tools > Packs > Autoload), or no pack in it with a game for the menu. So
for the hub, **leave the packs with games unticked**: a match installs what it needs.

`ReplicatedStorage`'s `GlacierRole` attribute says which it is, as
`Glacier.ServerRole()` does.

A custom game pays half the XP and credits of an official one, weapon XP too
(`sv_custom_pay`, docs/CAREER.md).

## Finding, or making, a server

Pick a mode (in Zombies, a map) and you are sent to the fullest official
server of it that has a seat for you and your party and is not too far on: in
Zombies that is one still under round 6 (`sv_zombies_late_round`, 5, is the
last that is joined). If there is none, a new one is made, and the next person
looking finds it. The map of an official Zombies match cannot be changed in
its lobby.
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
`GlacierHubLocks`, and for friends `GlacierHubWho` and
`GlacierHubInvites`), which need nothing set up. `HubLogic` has the rules
(who is sent where, who has a seat) in plain Lua, tested by
`tools/test_hub.lua`; `HubServer` does the talking.

## Friends

**F** (Triangle, Y on Xbox) on the main menu, or in Zombies' lobby, opens
your friends list, and shuts it; FRIENDS in the menu does the same, with how
many are online beside it.

- Those **online** are listed, the ones in this game first, each with what
  they are doing: the mode and map they are in, "At the main menu", or what
  else they are playing. SHOW OFFLINE adds the rest.
- Each has the emblem of their **rank** before their name, and beside the list
  their rank, prestige and K/D ([CAREER.md](CAREER.md)).
- **Pick one** for what can be done with them:
  - JOIN, if they are in a match: you go in with them, a seat kept on the way.
    A full game, or a custom one closed to others, says so.
  - INVITE TO PARTY ([Parties](#parties)).
  - INVITE TO THIS MATCH, if you are in one: it comes up on their screen,
    whatever they are doing. They hold **F** (Triangle, Y) or press JOIN, and
    they are on their way. NOT NOW, or twenty seconds, puts it away; it stays
    first in their friends list for two minutes.
  - INVITE TO THE GAME, for one who is playing something else. This and INVITE
    FRIENDS, for anybody, open Roblox's own invite window.
  A friend who takes it goes straight in to the match you are in; if you are
  not in one yet they wait at the main menu, and are asked in when you are.
- **WHO CAN JOIN**, in a custom game: EVERYONE, FRIENDS or NOBODY, changed by
  the host while it goes on. The host's own invites open it whatever it is at.

### Parties

Friends who stay together from one game to the next, whatever it is: a match of
Domination, then Zombies, then the menu, without inviting each other again.

- **INVITE TO PARTY** on a friend in the list makes one, with you as its leader.
  They get it on their screen wherever they are, and hold **F** or press JOIN.
  Up to six (`sv_party_max`; 0 for no parties).
- **The leader picks what is played.** FIND A MATCH, the server browser, a
  custom game, a friend's match: everyone goes, with seats kept for all of you.
  A match with room for only some of you is not picked. The others find those
  lines shut, and can leave the party to go on their own.
- **Leaving a match**, the leader chooses LEAVE WITH YOUR PARTY, which takes
  everyone back to the menu for the next one, or LEAVE ALONE.
- One who is on another server when the party sets off is asked over. **JOIN
  YOUR PARTY** is on the main menu while it is in a match you are not in.
- Your party is in the corner of the main menu, and under YOUR PARTY in the
  friends list, where the leader can hand it over (MAKE LEADER) or put
  somebody out. If the leader goes, the next one leads.
- One who drops out of the game has 75 seconds to come back to it.
- In Multiplayer a party is put on the same side, and kept there when the
  sides are evened out. Free For All has no sides.

The rules are in `GlacierModules/Party` (`tools/test_party.lua`); `HubParty`
keeps them, in the memory stores `GlacierParties` and `GlacierPartyOf`, and
tells the servers its members are on. A pack asks `Glacier.PartyOf(plr)`,
`Glacier.LeadsParty(plr)` and `Glacier.PartyHere(plr)`. As with invites, none
of it is there in Studio: it needs the published game.

### Roblox's own Join button

The Join button on a friend's Roblox profile, or in Roblox's friends list, is
not ours, and Roblox does not let it through to a match (a *reserved server*)
unless the place allows it: the friend gets an error about permission. Roblox
has had a setting for this since December 2026, a beta called **Let Players
Join Friends in Reserved Servers**
([announcement](https://devforum.roblox.com/t/beta-let-players-join-friends-in-reserved-servers/5025081)).
Turn it on for the place, on the Creator Dashboard. The match then looks at the
door itself: one who comes to a full game, or to a custom one closed to them, is
sent to the main menu and told why. A friend whose Roblox privacy lets nobody
join them cannot be joined with that button, but can from this list. Whoever
pressed Join and only got as far as the main menu is taken on to the match.

### How it is done

Only a friend is ever told where you are, let in after you, or asked in. Who is
in which match, or at the menu, is kept in the memory store `GlacierHubWho` for
five minutes at a time. An invite goes to the server the friend is on by
MessagingService (a topic a player, `GlacierFriend<user id>`), and is kept in
`GlacierHubInvites` for one who is between two servers. A server goes on with
the version of the game it began with, and friends can come in to it whatever
version they have; only FIND A MATCH keeps to the newest.

A pack's own menu opens the list with `Glacier.OpenFriends(theme)`; the invite on
the screen (`Player/InvitePop`) needs nothing from a pack. In Studio there is one
server, so nobody can be joined or invited there; that needs the published game.

**Bots are your friends too**: a bot takes the name and avatar of a friend of
somebody in the server who is **not** online ([Bots](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/MULTIPLAYER.md#bots), and
[Zombies' companions](https://github.com/HuzzySnuzzy/Glacier-Enfrosted/blob/main/docs/ZOMBIES.md#the-companion)). `Glacier.OfflineFriend(taken)`
gives a mode of your own one, `sv_bot_friends 0` turns it off. The rules are
in `GlacierModules/Friends` (`tools/test_friends.lua`).

## Classes

**CREATE A CLASS** on the main menu, in the Zombies lobby and in a match:
five classes down the left, and what is in the one you are looking at beside
them, a box for each thing. The same two buttons wherever there are classes:

| On a class | PlayStation | Xbox | Mouse and keys | Touch |
|---|---|---|---|---|
| Use it (**IN USE**) | Cross | A | left click, Enter | touch it twice |
| Edit it | Square | X | right click, E | touch it, then a box |

Pick a box to change what is in it.

| Box | |
|---|---|
| **PRIMARY**, **SECONDARY** | the guns by sort (Pistols, SMGs, Rifles, Shotguns, LMGs, Snipers, Launchers..), each with what it is like against the one you have: green squares gained, red ones lost |
| the four under a gun | its **CAMO**, and three **attachments**. "!": it goes where another one is, which comes off. LEVEL 9: it unlocks when that gun gets there (docs/WEAPON_LEVELS.md) |
| **MELEE**, **GRENADE** | the blade V swings, and what you throw |
| **ABILITY** | one small extra (below) |

**Zombies has five classes of its own:** the pistol you start with, its camo
and attachments, an ability, and the **five cards** a card machine
draws yours from ([CARDS.md](CARDS.md)).

All of it works with a controller (D-pad or stick, A, B), the arrows, Enter
and Backspace, a mouse, or a finger (the first touch on a thing to pick says
what it is, the second takes it). A change is saved as you make it, and yours
from the next spawn. What you do not own has its price on it: picking it
sells it to you there (docs/CAREER.md). A gun you did not change here comes as the gunsmith has
it; one you did comes as this class has it, in this class only.

Every weapon loaded can go in one, by its module:

| Field | |
|---|---|
| `slot = "primary"`, `"secondary"`, `"melee"` | the part it goes in. A gun with none goes by its `ammoType`: a pistol is a secondary |
| `throwable` | a grenade |
| `price` | credits it costs to own; 0: everybody has it |
| `loadout = false` | never offered |
| `loadout = "primary"` (or another part) | offered there, whatever its slot |

`sv_class_banned` (`Railgun, hellock`) is what nobody starts with; it can
still be found, bought or given. A class keeps what you picked even where a
server does not have it: there you get the closest it has.

- **Multiplayer:** the class you have chosen at every spawn. Change it from
  the menu whenever you like, or while you are dead; it is yours from the
  next spawn.
- **Zombies:** at the start of each life, what `sv_zombies_class` allows
  (the lobby's **Starting Class**): `sidearm` (**Your pistol**), your Zombies
  class; `all` (**Whole class**), the guns, blade and grenade of your
  multiplayer class with it; `pistol` (**Map's pistol**), none of it.

### Select a class

On the way into a game the same five come up, with what is in the one you are
on beside them, and the same two buttons. Use one, and in you go with it.

| | PlayStation | Xbox | Mouse and keys | Touch |
|---|---|---|---|---|
| Go in with it | Cross | A | left click, Enter | touch it twice |
| Change what is in it first | Square | X | right click, E | EDIT THIS CLASS |

- **Multiplayer:** when you join a match, and as each new match starts. The
  others can begin without you: whoever has not picked goes in with the one
  they used last as the countdown ends. Rounds and respawns do not ask again.
  Dead, Square (or E) is **CHANGE CLASS**: you are not brought back until you
  have picked, and no sooner than you would have been.
  Then you are in as soon as you may be, without asking (below).
  `mp_pickclass 0`: nobody is asked.
- **Zombies:** as a game starts, and when you join one. The first round waits
  until everyone has picked, or `sv_zombies_class_time` (20 seconds; 0: nobody
  is asked). What is in a class cannot be changed here, only in the lobby.
  Not asked when `sv_zombies_class` is `pistol`: nothing of theirs would count.

### Abilities

One a class, in `GlacierModules/Abilities`. They unlock with the XP of all
your guns together (`sv_weapon_xp 0` or
`sv_weapon_unlocks 0`: all open).

| Ability | XP | |
|---|---|---|
| Light Foot | 0 | moves 5% faster |
| Long Wind | 2,500 | sprints for twice as long |
| Scavenger (multiplayer) | 5,000 | walk over a gun of a kind you carry and take its ammo |
| Deft Hands | 7,500 | reloads 25% faster |
| Deep Pockets | 15,000 | one more grenade |
| Head Start (Zombies) | 10,000 | 500 more points at the start of a game |
| Thick Skin (Zombies) | 30,000 | 50 more health |

A new one is a line in `Abilities.LIST`: `modifiers` are any of
`Glacier.SetModifier`'s; `grenades`, `points` and `health` are more to start
with; `scavenger` is the one below. Their pictures are one sheet, `assets/menu/abilities.png`
(`tools/make_ability_icons.py` draws it): after a change, upload it and put its id in
`Abilities.SHEET` (0: each shows its first letters), and how many of its cells
have a sign in `Abilities.DRAWN` (those after show their letters).

**Scavenger.** Walk over a gun lying there of a kind you carry (its
attachments and camo don't matter) and its rounds are yours: what was in it,
and what its owner had spare for it, as far as you have room. **+17  AK-47**
shows over your ammo. Emptied, the gun is gone; with no room it stays. It works
while the class with it is on you. `sv_pickupAmmo` is who can: `scavenger`
(this ability), `all` (everybody, in any mode) or `off`.

### In a game mode

- `Glacier.GiveClass(plr, opts)` gives the multiplayer class (`knife = true`:
  its blade is what V swings, not a weapon in a slot).
- `Glacier.PlayerClass(plr, index, set)` looks at one. `set` is `"mp"` (when
  left out) or `"zombies"`.
- `Glacier.WearClass(plr, set)` puts one on without giving its guns, for a
  mode that hands them out itself: its ability works, and each of its guns
  comes with its attachments and camo however they get it (`KittedGun`).
  `Glacier.TakeOffClass(plr)` when the mode stops.
- `Glacier.PickClass(plr, set, till)` puts **SELECT A CLASS** up before you let
  somebody in. `Glacier.On("ClassPicked", function(plr, index, set) end)` says
  which they picked: spawn them then. `index` is nil when they went back
  without. `till` (the server's time, or nil) is when you put them in all the
  same; it is only counted down there. Giving them a class takes the screen
  down, and so does `Glacier.PickClass(plr, nil)`. It returns false when there
  is no such screen: spawn them at once. While it is up the player has the
  attribute `PickingClass`, also when they put it up themselves while dead.
- `Glacier.OpenClasses(theme)` opens the screen over any menu:
  `theme.look = "zombies"` for the Zombies ones.

Server: `LoadoutServer`. The rules: `Loadouts`, `Abilities`, `WeaponBars` (the
squares) and `BoxNav` (which box is next), tested by `tools/test_loadouts.lua`
and `tools/test_classmenu.lua`. The screen: `Player/ClassMenu`, a `MenuScreen`
board (boxes in place of a list; `page:Box`).

## A pack's game on the menu

The menu knows no game of its own: every line on it, and every server behind it,
comes from `Hub` in a pack's PackInfo. With the pack in the place its game is on
the menu; without it, it is not.

```lua
Hub = {
	Game = "infection",                -- its name in here: letters, figures and _
	Title = "INFECTION",               -- its line on the menu, and its page's title
	Desc = "Outlast the infected.",
	Order = 40,                        -- where in the list (Multiplayer 10, Zombies 20, the Tycoon 30)
	Accent = Color3.fromRGB(120, 230, 120),
	Find = "mode",                     -- FIND A MATCH: "mode" picks a mode, "map" a map, "now" goes straight in
	Class = "mp",                      -- played with the engine's classes: "mp" or "zombies"; left out: none
	Versus = true,                     -- players against players: deaths count in a K/D
	Tips = { "The infected cannot swim." },  -- on the loading screen on the way there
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

The top of `Glacier1/HubCatalog` has every field. Two packs with the same `Game`
share it: a pack with nothing but `Game = "mp"` and its `Modes` adds them to
Multiplayer.

`Rules` are cvars, set for the match and put back after it. `AddOn = true`
in PackInfo offers a pack in custom games even though it has systems of its own.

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

**Its pictures** are in `art/menu_backdrop/` (`sky`, `ice_back`,
`ice_front`, `sprites`), drawn by `tools/art/zombies_backdrop.py --look
glacier`, and their uploaded ids in `MenuArt`'s `glacier`. One with no id
uses Zombies' own, tinted blue.

## The loading screen

One screen, in place of Roblox's own, for **joining** and for **moving
between servers** (Find a Match, the server browser, back to the menu). The
picture fills it and drifts slowly, snow falls in front of it, the logo is
top left, and a tip at the bottom changes every few seconds. Joining, it has
the bar, what is loading and **Skip** (Cross / A on a controller); moving, it
says where to: "HARDPOINT / ICEBREAKER".

- **`ReplicatedFirst/LoadLook`** is all of how it looks, and what to change:
  `PICTURE` and `LOGO` (image ids; 0: a plain night sky, and `NAME` in
  letters), `NAME`, and `TIPS` -- a line each, shown on the way to any game. A
  game's own are `Tips` in its pack's `Hub`.
- **`ReplicatedFirst/LoadScreen`** shows it on joining. Roblox carries the
  screen from the last server into the next, and this one takes it over
  there, so nothing flashes in between. It stays until the packs, what they
  show, the mode and its map are in: one screen from joining to playing.
- **`Player/TravelScreen`** hands it to Roblox as a teleport starts, and
  stays up while one that failed is tried again (up to four times, further
  apart), and comes down with why when it is given up. Roblox itself can get
  stuck on a teleport that failed: then every try fails until the player closes
  Roblox and opens it again, and they are told that after the second. Studio has no teleports, so there you
  only see the joining one.

**Its pictures** are in `art/loading/`: `loading_screen.jpg` (a frozen
valley, an icebound ship and a hut with its lights on; nobody in it) and
`logo.png`. Upload both and put the ids in `LoadLook`. Rendered by
`tools/art/key_art.py loading <out folder>`.

A map being loaded has a screen of its own over the game, with that map's
picture (`Player/MapLoading`, README.md).

## Its page on Roblox: the icon and thumbnails

In `art/game/`, all rendered from the engine's own parts (its bodies, camos,
zombie faces, menu sky and maps' looks) by `tools/art/key_art.py`:

| File | For |
|---|---|
| `icon_512.png` (`icon_1024.png`, larger) | **Icon**. No words on it: at 150 pixels they can't be read |
| `thumbnail_main.jpg` | The first **Thumbnail** |
| `thumbnail_zombies.jpg`, `thumbnail_multiplayer.jpg` | The other two. With two to five, Roblox can show each player the one they are likelier to pick |
| `clean/` | The three without a name on them |
| `name.png` | The name alone, see-through round it |

Upload them at create.roblox.com: the game, **Configurations** > **Places**, the
start place, then **Icon** and **Thumbnails**.

Another name goes on in under a minute, without rendering the scenes again:

    FONT=Oswald.ttf python3 tools/art/key_art.py letter art/game --title "ANOTHER NAME"

They keep to what Roblox allows on a game's page: no gun at the viewer or at
anybody, no crosshair, no blood, nothing gory. Keep a new one to that too.
