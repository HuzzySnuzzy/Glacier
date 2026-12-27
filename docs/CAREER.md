# Credits, ranks and prestige

Every player has one career for the whole game: the same credits, rank and
weapons in every mode, map and pack. It is in their own save (docs/SAVES.md).

- **Credits** buy weapons and some camos, once and for good.
- **XP** fills eleven ranks. A full last rank can **prestige**, ten times.
- **An emblem** for each rank of each prestige, 121 in all, stands before the
  player's clan tag and name wherever the game writes it: `[emblem] [ICE] Name`.

The rules are `GlacierModules.Career`, every number is in
`GlacierModules.CareerSettings`, and `CareerServer` keeps it. A client only
asks.

## What pays

| | XP | Credits |
|---|---|---|
| A player killed | 100 | 10 |
| ...to the head, more | 50 | 5 |
| A match's bot killed | 50 | 5 |
| A zombie or any other NPC killed | 15 | 1 |
| ...to the head, more | 5 | half |
| An assist | 30 | 3 |
| A point scored for the objective (a flag is 100 to 200) | 1 | a tenth |
| A streak in Multiplayer: 5, 10, 15 kills without dying (docs/MEDALS.md) | 250, 500, 750 | |
| ...20, 25 and 30; every kill after 30 | 1,000 each; 100 | |
| A match played to its end (five minutes in it; less for less, up to half more for longer) | 500 | 100 |
| ...and won, more | 500 | 100 |
| A round of Zombies survived, times how many this game (up to 20) | 50 | 10 |
| A new rank | | 150 |
| A prestige | | 3,000 |

Nothing for yourself, for a mate, or for anything with a `NoXP` attribute.
What is earned before a player's save has loaded is paid when it has.
`sv_career_scale 2` is a double XP weekend.

**Custom games pay half** (`sv_custom_pay 0.5`), and so do private servers:
XP, credits and weapon XP. Lower it to pay less, 0 for nothing. A host can't
change it without cheats, and then nothing is saved.

## Ranks and prestige

Recruit, Private, Corporal, Sergeant, Staff Sergeant, Master Sergeant,
Lieutenant, Captain, Major, Colonel, General. The last rank of prestige 10 is
the **Red Star**. The first time through takes 52,000 XP; each prestige takes
a tenth more of that than the one before it.

Prestiging starts the ranks again with the next set of emblems. Weapons,
camos, credits and weapon levels stay.

| Prestige | Its emblems |
|---|---|
| 0 to 3 | gunmetal, bronze, silver, gold |
| 4 | cobalt, with the first frost on it |
| 5 | steel, white with it |
| 6 | polar night, a snowflake behind |
| 7 | northern lights, icicles under |
| 8 | sapphire ice in a frozen wreath |
| 9 | clear glacier ice |
| 10 | black and red, and the last a glowing red star in barbed wire |

**The pictures** are `assets/emblems/emblems_1.png` and `emblems_2.png`, drawn
by `tools/make_emblems.py`; their uploaded ids are in `GlacierModules.Emblems`
(`Emblems.SHEETS`). After drawing them again, upload both and put the new ids
there. With an id at 0 a plate in the prestige's colour with the rank's number
stands in.

## Weapons for sale

A weapon with a price has to be bought before it can go in a class. It can
still be picked up, bought off a wall or given by a mode without that.

- **Its price** is `price` in the weapon's own module: Dev Tools > Weapons, or
  `price=` in the Balance sheet. `0`: everybody has it.
- One without gets the price in `CareerSettings.prices`, and one that is not
  there the price of its sort (`CareerSettings.sorts`).
- A price is the whole game's: a mode's own balance sheet leaves it out.

| Free | |
|---|---|
| M4A1, Trench Gun, M1911, USP, Knife, Bayonet | 0 |

| For sale | |
|---|---|
| Glock | 500 |
| AK-47 | 1,500 |
| MP40 | 1,500 |
| M-14 | 2,000 |
| Flintlock | 2,500 |
| Negev | 3,500 |
| Hellock | 4,000 |
| RPG-7 | 5,000 |
| Railgun | 10,000 |

What `sv_class_banned` names (Railgun and Hellock) can't go in a class, so the
store doesn't show it either.

A class with a weapon its player does not own gets the closest one they do.

## Camos: bought or earned

- **With a `price`** in its module, a camo is bought, and is then theirs **for
  every weapon**. It is on no weapon's ladder. Pink Glitter is one (2,500).
- **Without one**, a weapon's level unlocks it, **for that weapon** only
  (docs/WEAPON_LEVELS.md).

## In the menus

**STORE** and **BARRACKS** are on the main menu, in multiplayer's and Zombies'
own menus, in a match's menu and in the Zombies lobby. Both work with a
controller, the keyboard, a mouse or a finger.

- **Store:** every sort of weapon, and the camos, each with its price or YOURS.
  Picking one shows what you would have left before you buy it.
- **Barracks:** your emblem, rank, record and K/D; **PRESTIGE**, **CLAN TAG** (up
  to four letters, through Roblox's text filter), **EMBLEMS** (all 121) and
  **ACCOUNT RESET**.
- **Create a Class** and the gunsmith show the price on what isn't yours, and
  sell it there and then.
- **Account Reset** wipes the player's whole save: rank, credits, what they
  bought, weapon levels, classes, gunsmith presets, settings, and every pack's
  own progress. It is asked twice, with five seconds before the second answer
  counts, then the player is sent out and comes back new. It can't be undone.

## K/D

Kills for each death, against players and a match's bots, in Multiplayer. Any
death in one of its matches counts, a fall too; Zombies counts for neither.
It is in the Barracks, in the friends list for each of your friends beside
their rank, and on the big scoreboard (Tab), where it is that match's own.
Deaths were not kept before, so it starts at a dash for everybody.

## Settings and console

| | |
|---|---|
| `sv_career` | credits and ranks (1). 0: none of it, and every weapon is everybody's |
| `sv_career_scale` | XP and credits paid, times this (1; needs `sv_cheats`) |
| `sv_custom_pay` | the share a custom game or a private server pays, weapon XP too (0.5; needs `sv_cheats`) |
| `sv_career_unlocks` | what has a price has to be bought (1). 0: all of it is open here |
| `career` | your rank, prestige and credits |
| `buy <gun \| camo> <name>` | `buy camo Glitter` |
| `clan_tag [ICE]` | up to four letters; nothing: none |
| `credits_give <n>`, `rank_xp <n>`, `rank_set <rank> [prestige]`, `unbuy` | for trying it out (`sv_cheats`) |

**The developers** give and take any of it, from anyone, on the mod menu's DATA
page ([SAVES.md](SAVES.md), Changing someone's save).

**Who can change it:** on the hub and on official servers nobody but the
developers: there is no host, so nobody is an admin, and console commands and
settings are refused by the server. A custom game's host is an admin of that
game only, and can turn `sv_cheats` on in it. Until they do, what cheats lock
(`sv_career_scale`, `credits_give`, `rank_set`) is refused. Once they have, a
career there is a copy for as long as that server runs: it works while the
player is there and is not saved. The developers' own are.

## From a pack (server)

| | |
|---|---|
| `Glacier.CareerEarn(plr, what, times)` | pay for `what`, a line of `CareerSettings.pay` (add your own there) |
| `Glacier.Credits(plr)`, `Glacier.GiveCredits(plr, n)` | how many; give, or below 0 take |
| `Glacier.Owns(plr, "gun" or "camo", name)` | may they use it |
| `Glacier.On("Promoted", fn(plr, rank, prestige))` | a new rank |
| `Glacier.On("Bought", fn(plr, kind, name))` | something was bought |
| an NPC's `CareerPay` attribute | the line of `pay` its kill is worth, if not `npc` |

On the client `Glacier.OpenCareer("store")` or `("barracks")` opens them over
any menu, with `CloseCareer` and `CareerOpen`. `Glacier.Emblems` draws an
emblem and a name with its tag; a player's `Rank`, `Prestige` and `ClanTag`
attributes are what it reads, and a model can have them too.

Tests: `lua5.1 tools/test_career.lua`.
