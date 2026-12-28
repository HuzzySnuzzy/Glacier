# Water

Swimming, Source-style (Half-Life, CS): you swim where you look.

## Making water

Two kinds, and both swim the same:

- **A part tagged `Water`** (Dev Tools, Tag tab), or a Model tagged `Water`
  (every part of it). It is a volume: a pool, a tank, a flooded room. The
  server switches its collision, casts and touch off (`WaterServer`), so you
  swim *in* it, nothing stands on its surface, and bullets go through. How it
  looks is up to the map: a transparent blue part (Glass or SmoothPlastic,
  Transparency about 0.5) reads as water. It counts by its box, so a Ball or
  Cylinder swims as the box around it. Build the basin out of ordinary solid
  parts.
- **Roblox Terrain water**, read from the voxels. Off with `sv_terrainwater 0`.

**To try it:** Dev_Baseplate has a pool east of the spawns (`WaterDemo`): a
ladder up the outside, a knee-deep shelf at the near end, nine studs deep at
the far end, and a ladder out.

## How deep

The engine counts depth as Source does (`Water.Level`), from your feet, your
middle and your eyes:

| Level | | What happens |
|---|---|---|
| 0 | dry | |
| 1 | feet in | you walk as normal (wading), with a splash going in from a height |
| 2 | waist in | **swimming** |
| 3 | eyes under | swimming, the view tinted and blurred, sound muffled, guns will not fire |

## Wet

What goes into the water comes out wet (`Player/Wetness`, as the rain does it):
darker, shinier and covered in beads of water, at once. You see it on your own
arms and gun (your body, in third person), and on everyone else with
`cl_weather_bodies 1` (Options, World: Everyone wet and frozen).
Only what went in: wading past the shins wets the legs, swimming everything
under the surface, a dive all of you. Players, NPCs, corpses, their guns; your
own arms and gun from waist-deep on. Out of it, water streams off for a few
seconds, then drips, and each part dries over half a minute from when it left
the water -- sooner somewhere hot; in the cold it freezes on. The options'
**Wet arms and gun** (`cl_weather_wet`, 0-2) is how much; 0 turns it off.
The beads are the rain's picture (`beads` in `GlacierModules/RainImages`).

## Swimming

- **Steer with your view.** W goes where you look, pitch and all: look down
  and press W to dive, look up to surface. A, S and D are the same, turned.
- **Space** rises (`sv_swimup`, 9.1 studs/s), **Ctrl** sinks the same.
- **No input**: you drift down slowly (`sv_watersink`, 4.4 studs/s).
- **Speed** is `sv_swimspeed` (0.8) of what you would walk at. There is no
  sprint in the water, and no gravity.
- The water drags on every axis (`sv_friction` x `sv_waterfriction`), so
  you glide to a stop. Falling in, it takes your speed off within a few
  studs, and **waist-deep water takes the fall**: no fall damage.
- On the bottom you wade: the walk, slowed, and you can step up stairs.
- **Getting out.** A ladder in the water is climbed, not swum. At an edge,
  hold **Space and W** against it with your eyes out of the water and you
  hop out onto it (the water jump: straight up, hard enough to clear it, at
  least `sv_waterjump`, and pushed gently onto it).

The body plays `Swim` (AnimDefs) off the bottom: the fall pose until a swim
animation of its own is put there. The stroke (`swim` in SoundKeys) loops on
the feet channel while you move, and `splash` plays going in.

## Weapons

With your head under (level 3) a **gun will not fire**: a click instead. A
blade still swings, and grenades and items still work. A gun is anything with
a fire rate and a finite magazine (`Water.IsGun`). The server refuses a shot
whose muzzle is under water too. `sv_water_noguns 0` lets everything fire.

## Breath

The engine has no breath of its own: a pack adds it if it wants it. Entropy
Station does: a breath bar that empties over 15 seconds with your head under,
then you drown ([ENTROPY_STATION.md](https://github.com/HuzzySnuzzy/Glacier-Entropy-Station/blob/main/docs/ENTROPY_STATION.md)).

## Settings

| Cvar | Default | |
|---|---|---|
| `sv_terrainwater` | 1 | Terrain water swims, as tagged parts do |
| `sv_swimspeed` | 0.8 | of your walking speed |
| `sv_swimup` | 9.1 | studs/s Space rises, and Ctrl sinks |
| `sv_watersink` | 4.4 | studs/s you drift down with no input |
| `sv_waterfriction` | 1 | times `sv_friction`, on every axis |
| `sv_waterjump` | 23.3 | studs/s up, at least, hopping out at an edge |
| `sv_waterjump_push` | 4.5 | studs/s onto the edge meanwhile |
| `sv_water_noguns` | 1 | guns will not fire with your head under |
| `cl_underwater_fx` | 1 | tint, blur and muffle while your view is under |

## From code

`ReplicatedStorage.GlacierModules.Water`, on either side:

```lua
local Water = require(game.ReplicatedStorage.GlacierModules.Water)
Water.Contains(point)              -- in water, either kind?
Water.Level(feet, centre, eye)     -- 0 dry .. 3 eyes under
Water.PartAt(point)                -- the tagged part it is in, or nil
Water.IsGun(weaponStats)           -- would it be blocked under water?
```

On the client, `State.waterLevel` is your own level, every physics tick.

## NPCs

NPCs swim:
- **Wading.** Where their feet reach the bottom, they walk.
- **Swimming.** Deeper, they float with their heads and shoulders out, at
  `sv_swimspeed` of their pace, playing the Swim animation.
- **Getting out.** They climb out onto a bank up to about 4 studs above
  their feet.
- **Routes.** They prefer land. Tagged parts are labelled `Water` for
  pathfinding, as Terrain water is, and water costs 20 times as much to
  cross.

A kind with `swims = false` keeps out:
- Its routes refuse water, and it never wades in past its knees.
- A target in the water is fought from the shore: shot if it's armed,
  waited for if not.
- With your head under water it can't see or hear you from land. Dive, and
  after its `memory` it loses interest (NPC.md).
