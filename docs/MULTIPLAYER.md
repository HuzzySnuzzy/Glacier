# The Multiplayer pack

`src/ServerStorage/Packs/Multiplayer`: five modes and two maps.

| Mode | | Wins at |
|---|---|---|
| Team Deathmatch | every kill is a point | 75, or 10 minutes |
| Free for All | the same, on your own (8 players) | 30, or 10 minutes |
| Hardpoint | one zone at a time, a point a second for the side alone in it; it moves every minute | 250, or 8 minutes |
| Domination | three flags: stand by one to take it. A point for each every 5 seconds | 200, or 15 minutes |
| Search and Destroy | one life a round; plant the bomb or stop it. Sides change every 3 rounds | 4 rounds |

A match starts with one player, bots making up the rest (with `mp_bots 0`
it waits for two, except in Studio and in somebody's own game). Everyone
picks a class on the way in ([HUB.md](HUB.md#classes)). It counts
down with everyone held at their spawn, plays, shows who won, and
goes on to another map. Sides are kept even. Health comes back after 5
seconds unhurt. Kills, streaks and objectives win medals (docs/MEDALS.md). The
last ten seconds, and the ten before it starts, tick.

The kill that wins a match, a Search and Destroy round's last kill or defuse,
and the bomb going off are in slow motion (`sv_slowmo 0`: not). Everyone is
free to move meanwhile, and who won is said as time comes back. A match that
ends on the clock or on points is slowed a little too.

Every match, and every round of Search and Destroy, starts on a clean map
(`Glacier.CleanMap`, docs/ARCHITECTURE.md): no bodies, dropped guns, smoke,
blood or bullet holes from before, everything broken whole again, doors as
they were.

The menu it is on, finding a match, custom games and classes are Glacier's:
[HUB.md](HUB.md).

## On the screen

The match itself is bottom left (time, score, the flags or the bomb). Bottom
right is a **hologram** (`Systems/Multiplayer/Pad`, on `Glacier.HudDevice` with
`look = "holo"`: docs/PACKS.md): your ammo, its magazine as a row of lights, both
kinds of grenade, the gun's name, and a ring with the d-pad on it.

| | D-pad | Key | |
|---|---|---|---|
| up | the scoreboard | Tab | your place in the match; gold when it is first |
| down | drop the gun | H | dark with a blade in hand |
| left | your classes | L (`mp_classes`) | opens Create a Class; what you change is there when you next spawn |
| right | third person | (none) | bright while it is on |

In the middle is your class's ability, or the bomb while you carry it. Once a
bomb is planted its seconds are there, large and red, for everyone. A hit makes
all of it flicker, and the scale round it turns with you (its arrow is north).
A key bound to something else is the one it shows. Its picture is
`assets/hud/holo.png`; until that has an id (`GlacierModules/HoloImages`) the
engine's own ammo is there. Tested by `tools/test_hudholo.lua`.

## How it feels

Zombies' movement, with what Black Ops' multiplayer has on top. While a
match runs it sets these, and puts every one back when it stops:

| | |
|---|---|
| Sprint | Shift, for everyone: 1.5 times a run, for 4 seconds. Firing or aiming ends it, and the gun takes 0.2 s to come up |
| Run | 0.8 of the engine's own; 0.8 of that sideways, 0.7 back, and by the gun: a pistol or the shotgun all of it, a rifle 0.95, the machine gun 0.875 |
| Stopping, jumping, falling | quick to stop, 39 units high, no air strafing; a fall hurts from 128 units |
| Aiming | every gun, at half speed. Aimed, rounds go where the sights are, moving or not; from the hip they spread |
| Being hit | knocks your view and hardly slows you |
| Knife | V, one blow, with a lunge. It is your class's blade and takes no slot |
| Carrying | two guns, any two: with both hands full, one off the floor is swapped for the one you hold. Grenades are in a pocket (G) |

They are the `SETTINGS` table at the top of `TeamDeathmatch/Core`.

**The guns** have numbers of their own there, in `TeamDeathmatch/Balance`:
three or four hits kill, a headshot counts 1.4, not four. The weapon
modules are not touched, and Zombies keeps its own. Change them in Dev
Tools > Weapons > **Balance** with **Multiplayer** picked: one set, for every
mode of the pack.

`gamemode Hardpoint` starts one by hand, and the mod menu has a Multiplayer
page (`mp_match_restart`, `mp_match_end`, `mp_match_score CT 10`).

| Cvar | Default | |
|---|---|---|
| `mp_scorelimit` | 0 | what wins (rounds, in Search and Destroy); 0: the mode's own |
| `mp_timelimit` | -1 | minutes (a round's, in rounds); 0: no clock, -1: the mode's own |
| `mp_respawndelay` | -1 | seconds dead before you may come back in; -1: the mode's own |
| `mp_respawnauto` | 5 | seconds dead and you are back in without asking; 0: as soon as you may be |
| `mp_minPlayers` | 2 | how many it waits for |
| `mp_countdown` | 8 | seconds held at the spawn first |
| `mp_pickclass` | 1 | everyone picks a class on the way into a match (0: in with the one they used last) |
| `mp_spawnshield` | 1.5 | seconds nothing hurts you after spawning, or until you fire |
| `mp_regen` | 5 | seconds unhurt before health comes back; 0: it does not |
| `mp_hardpoint_time` | 60 | seconds before the hardpoint moves |
| `mp_flagtime` | 8 | seconds one person takes to take a flag |
| `mp_planttime`, `mp_defusetime` | 5, 7 | seconds holding use |
| `mp_bombtimer` | 45 | seconds from planted to bang |
| `mp_bots` | -1 | bots make a match up to this many; 0 none, -1 the mode's own (12, or 8 in Free for All) |
| `mp_bots_most` | 4 | more players in the match than this, and there are no bots |
| `mp_bots_level` | mixed | how good they are: `easy`, `normal`, `hard`, `pro`; `mixed`: at random, with one pro on each side |

## Dead

**With respawns** (Team Deathmatch, Hardpoint, Domination, Free for All):
your body falls, and a second later you see through the eyes of whoever got
you, player or bot, until you are back. Nobody else can be picked. If they
die the view stays where it was, and goes back to them once they are up. A
fall, or your own grenade: you watch your own body.

**RESPAWN** is Space, a click, Cross / A, or a tap on the words, once the
mode's delay is over (2 to 4 seconds). Pressed sooner, you are in the moment
it is. Not pressed, you are in after five seconds (`mp_respawnauto`).

**With rounds** (Search and Destroy): your own side's eyes only, bots with
them, and no roaming camera. Click, RB / LB or tap for the next one. With
nobody left of yours the view stays where it was.

For a mode of your own: `plr:SetAttribute("SpectateOnly", id)` on the server
as they die, with a player's `UserId` or an NPC's `SpectateId` (an attribute
you give its puppet); 0 for nobody, nil for the usual.
(`tools/test_spectate.lua`)

## Bots

They fill a match up while there are few players: six a side, or eight in
Free for All. A player who joins takes a bot's place on their side, and
**with more than four players there are none** (in Search and Destroy they
finish the round first), unless a party leaves one side two or more short:
then they make up that side alone. They slip away when nobody is looking, or after
five seconds.

- **They play the mode.** They hold the hardpoint and watch the ways in,
  take and mind flags, carry, plant, guard and defuse the bomb, and look for
  a fight in the rest. A player on the attack gets the bomb before a bot
  does.
- **They play like people.** They run and sprint by turns, look aside, hop
  now and then, stop to watch a lane, chase one they have hit or let go,
  break off when badly hurt and come back once they have mended. They only
  know what they have seen or heard.
- **A dozen at once is no stutter.** They come in a moment apart, already
  dressed after their first life; bodies that fall together lie down a frame
  apart, for 10 seconds and 10 at most (`cl_ragdoll_time`, `cl_ragdoll_max`);
  dropped guns lie for 25 seconds, 12 at most (`SETTINGS` in
  `TeamDeathmatch/Core`).
- **Four levels.** A mixed match (`mp_bots_level`) has **one pro on each
  side**, and the rest are easy, normal or hard at random. The pro is the last
  of its side to make room for a player, and if it goes another becomes one,
  from its next life on. Pros are tagged PRO on the scoreboard. No two of a
  level are quite alike.

  | | reacts in | aim error | headshots | gun damage | drops you in, 25 / 55 studs |
  |---|---|---|---|---|---|
  | easy | 0.6 to 1.1 s | 3.5 to 5.4° | 2 to 7% | 80% | 4.9 / 12 s or more |
  | normal | 0.4 to 0.7 s | 2.6 to 3.5° | 5 to 9% | 90% | 2.6 / 4.7 s |
  | hard | 0.3 to 0.45 s | 1.8 to 2.5° | 8 to 13% | all of it | 1.5 / 2.4 s |
  | pro | 0.2 to 0.3 s | 1.1 to 1.6° | 14 to 20% | all of it | 0.9 / 1.2 s |

  **Their emblem says which.** Easy ones are new: prestige 0 or 1, of the
  lower ranks. Normal ones are prestige 2 to 5, hard ones 5 to 9, of any rank,
  and a pro has the **Red Star**, the last rank of prestige 10.

  (The last column: worked out for a rifle, from coming into view, on someone
  with no armour running across.) Better ones also trail a moving target
  less, fire longer bursts, turn on whoever shoots them in the back sooner,
  hear further, stand about less, and know when to get out.
- **Each is a friend who is not playing:** an offline friend of somebody in
  the match, by their display name, in their own avatar (R6) with only a band
  in their side's colour on the arm. One who comes in themselves takes the
  bot's place at once; one seen online somewhere is not in the next match.
  Everybody in the match sees those names. When nobody has a friend to spare,
  or with `sv_bot_friends 0`, one is **made up**: a name, a face, clothes and
  kit of its own (helmets, vests, rigs, belts, knee pads).
- **Each has one or two classes:** a gun with its own attachments and camo, a
  sidearm, a blade, a grenade. `sv_class_banned` goes for them too. They drop
  their gun like anyone.
- They are tagged BOT on the scoreboard, kills on them count, and you can
  watch your own side's while you are dead.

`mp_bots` and `mp_bots_most` set how many and `mp_bots_level` how good; a
custom game has **Bots** and **Bot difficulty** among its rules, and the mod
menu's Multiplayer page has them too. The code is in
`TeamDeathmatch/Core`: `Bots` (who comes and goes), `BotBrain` (what they
do), `BotRules` (numbers, tested by `tools/test_mpbots.lua`), and `BotKit`,
whose lists of names, clothes and kit are there to add to.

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
