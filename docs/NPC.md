# NPCs

Characters the server runs (`src/ServerScriptService/Glacier1/NPCServer.server.luau`).
A pack or a gamemode **defines** a kind of NPC: what it looks like, what it
carries and how it fights. The engine spawns, moves, aims, shoots and buries
them.

```lua
Glacier.DefineNPC("soldier", {
    weapons = { "USP", "M4A1", "Glock" },   -- one at random per spawn
    health = 100, armor = 40,
    damageScale = 0.5,                      -- of the weapon's damage
})
local model, npc = Glacier.SpawnNPC("soldier", cframeAtFeet, { weapon = "M4A1" })
```

## Console

| Command | |
| --- | --- |
| `npc_create <kind> [count]` | spawn in front of you (cheat) |
| `npc_list` | the kinds that can be spawned, and every one alive with its state and target |
| `npc_kill [kind]` | kill every NPC, or every one of a kind (cheat) |
| `npc_clear` | remove every NPC, living or dead (cheat) |
| `ai_disable 1` | freeze every NPC (cheat) |
| `ai_ignoreplayers 1` | NPCs do not see players (cheat) |
| `sv_npc_max` | how many may be alive at once (24) |
| `sv_npc_corpsetime` | seconds a body lies before it goes (15) |

## What one is

A server-owned R6 Humanoid in `workspace.NPCs`. It is walked by Roblox's
Humanoid and PathfindingService and animated on the server, so every client
sees the same thing without any extra syncing. It has Health on it like any
rig. Players' shots hit it through the ordinary trace by the part they meet,
so headshots, armour and falloff all count.

Its gun is a real weapon from the registry, with that weapon's damage, range,
falloff, armour rules, fire rate, magazine, reload, sound and tracer.
`WeaponServer.ShootFrom` resolves each shot against the same hit boxes players
shoot at. The NPC supplies the aim. Its error cone (`spread`) is wide just
after it spots you and tightens as it settles, and it widens again while you
move. It also waits a `reaction` delay before its first shot.

## How it thinks

A few times a second:

- **idle / wander**: nobody known, so it stands, or strolls within `wander`
  studs of where it spawned.
- **chase**: someone seen but out of range, so it runs at them by a path.
- **attack**: someone seen within `engageRange`, so it stands, side-steps now
  and then, faces them and shoots in bursts (automatic) or at a steady pace
  (semi-automatic). It reloads when the magazine runs out.
- **search**: it lost sight of them, so it goes to where they were last seen
  and gives up after `memory` seconds.

It sees in a cone (`fov`) out to `sight` studs, never through walls. It
**hears** gunfire within `hearing` studs and goes to look. Being shot alerts
it whichever way it was facing. Players on its `team` are friends.

NPCs are tagged `AimAssistTarget`, so controller aim assist helps onto them.

## Definition fields

All optional.

| Field | Default | |
| --- | --- | --- |
| `displayName` | the kind's name | the model's name |
| `health`, `armor`, `helmet` | 100, 0, false | |
| `weapons` | none | item classes; one at random per spawn |
| `walkSpeed`, `runSpeed` | 10, 16 | strolling / chasing |
| `sight`, `fov`, `hearing` | 160, 150, 100 | studs, degrees, studs |
| `memory` | 10 | seconds a lost target is searched for |
| `engageRange` | 140 automatic, 70 otherwise | studs it stops to shoot from |
| `reaction` | 0.45 | seconds from first sight to first shot |
| `spread` | 2.5 | degrees of aim error once settled |
| `headshotChance` | 0.1 | |
| `damageScale` | 0.6 | of the weapon's damage |
| `burst`, `burstPause` | {3, 6}, {0.35, 0.8} | automatic fire |
| `pistolPace` | {0.28, 0.55} | seconds between semi-automatic shots |
| `wander` | 30 | studs; 0 stands still |
| `team` | none | a Team name whose players it ignores |
| `hostile` | true | false: never picks a fight |
| `corpseTime` | `sv_npc_corpsetime` | |
| `appearance` | grey | `{ head, torso, arms, legs }` colours |
| `build(model, npc)` | | dress it after it is built |
| `onSpawn(npc)`, `onDeath(npc, killer)` | | |

`npc` tables carry `id`, `name`, `model`, `humanoid`, `root`, `weapon`,
`stats`, `state`, `target` and `home`.

## Not here yet

No melee for unarmed NPCs, no NPC-against-NPC teams fighting each other, no
cover-seeking, and no grenades.
