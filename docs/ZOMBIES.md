# Zombies

A round-based survival pack (`src/ServerStorage/Packs/Zombies/`). Waves of
the dead come out of the dark and tear the boards off the windows. Each round
brings more of them, and they take more killing. Points for every hit, kill
and board put back buy guns off the walls, doors into the rest of the map,
and, once someone throws the power switch, perks.

```
gamemode Zombies
```

It plays on the current map if that map has zombie spawns, else it loads
`sv_zombies_map` (**Zombies_Depot**, the pack's own). Everyone already
playing starts with the starting pistol; anyone else gets the join screen.
The pack is on by default. Until `gamemode Zombies` it only adds the mode,
the map and a hidden HUD.

## How a game goes

- **Rounds.** A short break, then a round: a number of zombies (more each
  round, half again for each extra player), a few on the map at a time
  (`sv_zombies_max_alive`, 24). When the last one dies the round is over and
  the next break begins. Walkers first, runners from round 3, sprinters
  after round 9. Health goes from 150 up by 100 a round to round 9, then
  10% more each round.
- **Going down.** You are out until the next round starts, when everyone
  who is down comes back, losing their perks. If everyone is down at once,
  the game is over: after a few seconds it starts again from round 1, with
  the map reset (boards up, doors shut, power off) and everyone's points
  and perks gone.
- **Health comes back** a few seconds after you were last hurt
  (`sv_zombies_regen`).
- **Grenades.** You start each life with two dev nades (G throws one),
  topped up to two at each break.

## Points

| For | Points |
|---|---|
| Starting | 500 (`sv_zombies_start_points`) |
| A hit on a zombie | 10 |
| A kill | 50 |
| A kill in the head | 100 |
| A board put back | 10 (500 a round at most) |

The HUD shows your points bottom right, with each gain or spend floating up
beside them. Everyone else's points are listed above yours. Hold Tab and
the scoreboard ranks everyone by points, with kills and downs beside them.

## What to spend them on

Buying is a hold: half a second on the use key (E, or X on a controller),
a bar filling under the prompt, so nobody spends 3000 points by brushing a
key.

- **Wall buys.** A gun on the wall: hold use to buy it, or ammo for it once you
  carry it (half the price). You carry two guns. Buying a third replaces
  the one in your hands (Third Hand lets you carry three).
- **Doors.** A door opens the way into another area. Its zombie spawns and
  windows only come alive once it is open.
- **Perks**, from a machine, once the power is on. Four at most; going
  down loses them.

| Perk | Cost | Does |
|---|---|---|
| Iron Hide | 2500 | 250 health instead of 100 |
| Quickhands | 3000 | reload twice as fast (the engine's `ReloadSpeed` attribute) |
| Rapid Round | 2000 | fire a third faster (a class bonus) |
| Fleet Foot | 2000 | run faster (`MoveScale`) |
| Third Hand | 4000 | carry a third gun |
| Second Wind | 1500 | when you go down, get back up where you fell (once) |

- **The power switch.** Thrown once (hold use). The perk machines start
  working and the map's `ZombieLight`s come on. On a map with no switch,
  the power is on from the start.

## Barricades

A window is a gap the zombies come in by, with boards across it (six,
unless set otherwise). A zombie standing outside tears a board off every
second or so. With every board gone, the gap is open. Players put boards
back by holding use: one goes up almost at once, then another every half
second for as long as you hold, 10 points each. Rounds go straight through
the boards and the gap, so you can shoot zombies on the other side.

## Making a map

Tag the parts with Dev Tools' Tag tab, which offers each of these tags
with its attributes (the pack's `MapTags`):

| Tag | What it is | Attributes |
|---|---|---|
| `spawn_any` | where players come in (the engine's) | |
| `ZombieSpawn` | where zombies come from: outside, out of sight | `Zone` (Start) |
| `ZombieWindow` | a part filling a gap in a wall, floor to head height, its front facing out. If you get the front wrong, the side nearer a zombie spawn counts as outside | `Boards` (6), `Zone` |
| `ZombieWallBuy` | a gun on the wall | `Weapon` (a weapon's class), `Cost`, `AmmoCost` |
| `ZombieDoor` | a part or model that goes when bought | `Cost`, `Opens` (the zone behind it) |
| `ZombiePerk` | a perk machine | `Perk` (ironhide, quickhands, rapidround, fleetfoot, thirdhand, secondwind), `Cost` |
| `ZombiePower` | the power switch | `Grid` (an engine power grid to turn on with it) |
| `ZombieLight` | lights that come on with the power | |

**Zones** tie it together. Everything starts in `Start`. A door's `Opens`
names another zone, and that zone's spawns join in once the door is
bought. Keep windows wide enough for a zombie (six studs) and floor-level:
zombies walk through, they don't climb.

**Zombies_Depot** has three areas: the office (start: a pistol and a rifle
on the walls), the yard behind a 750-point door (two perks, two guns) and
the workshop behind a 1250-point door (the power switch, four perks, the
LMG). Every part is a box to dress later. Its wall buys name the Base
pack's guns (`USP`, `M4A1`, `ak47`, `flintlock`, `negev`). A gun that isn't
installed reads "(not installed)" and can't be bought.

## Settings

| Cvar | Default | |
|---|---|---|
| `sv_zombies_map` | Zombies_Depot | the map loaded when the current one has no zombie spawns |
| `sv_zombies_start_points` | 500 | |
| `sv_zombies_start_weapon` | glock,USP | the first of these that is installed |
| `sv_zombies_break` | 12 | seconds between rounds |
| `sv_zombies_max_alive` | 24 | zombies on the map at once (the engine's `sv_npc_max` caps it too) |
| `sv_zombies_regen` | true | health back after a few seconds unhurt |

While the mode runs it turns off `mp_autorespawn` and `sv_dropOnDeath`, and
turns them back on when it stops.

**Sounds** are engine sound keys: a `SOUND` table at the top of
`Gamemodes/Zombies` (boards, buying, doors, power, perks) and `CUE` at the
top of the HUD (`Systems/Zombies/Client`, round start and end, game over).
Point them at sound keys of your own (a pack `Sounds` module).

The zombies are three NPC kinds, `zombie`, `zombie_runner` and
`zombie_sprinter`, defined when the mode starts. Dress them in Dev Tools'
NPCs tab.

## Cheats

The pack's own commands (its `Commands` module), with `sv_cheats 1`, and as
a **Zombies Menu** page in the mod menu (VIP and up):

| Command | |
|---|---|
| `zombies_points <n> [player]` | points |
| `zombies_skip` | end this round (every zombie gone) |
| `zombies_round <n>` | the next round to start |
| `zombies_power` | turn the power on |
| `zombies_doors` | open every door |
| `zombies_perk <perk\|all> [player]` | a perk, free |
| `zombies_boards` | every window boarded up again |

## Not here

Power-ups, a random weapon box, an upgrade machine, and being downed and
revived by a teammate. The game mode is one file
(`Gamemodes/Zombies.luau`) built so these can be added.
