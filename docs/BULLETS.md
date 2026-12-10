# Bullets through and off things

A bullet does not stop at the first thing it hits. At every surface it
can **glance off** or **go through**. If it does neither, it stops there.
Players' and NPCs' shots work the same way.

The path is worked out in `ReplicatedStorage.BulletPath`. The server runs it
to decide the shot (`WeaponServer`), and the shooter's client runs the same
function to draw the shot at once (`Player/Bullets`). The only chance in it
is the ricochet, rolled from the shot's own seed (the one the spread already
uses), so the shooter sees the path the server settles on. They differ only
where the two see a different world.

## At each surface

1. **Ricochet.** The flatter the bullet meets a surface, the likelier it
   glances off. The chance is highest at a grazing hit and falls to none at
   `maxAngle` degrees off the surface. It is the weapon's `chance` times the
   material's bounce (below). Off it goes, mirrored, with `spread` degrees of
   scatter, carrying `damage` of what it had. A shot glances `bounces` times
   at most.
2. **Penetration.** Otherwise it goes through if the surface is thin enough.
   Its thickness along the bullet's line, times its material's density, is
   what that costs. The cost comes out of the weapon's penetration power, and
   what is left carries on to the next wall. Each wall passed takes at least
   a tenth of the damage, and more the more of the power it ate:

   `damage x= clamp(0.9 - 0.6 x cost / power, 0.1, 1)`

3. **Stop.** Otherwise the bullet stops here.

**A body** (anything with a Humanoid: a player, an NPC, a dummy) is hit,
then gone through if the round has the power for it -- a **collateral**.
Each body costs `sv_penetration_body` (2.5) of the power, whatever its
size, and takes damage off as a wall of that cost would. A round goes
through `sv_collateral_max` (5) bodies at most, or the weapon's own
`collateral`. So an AK (power 3) goes through one body, with 40% of its
damage left for the next; a pistol or an M4 stops in the first; a weapon
with `penetration = 100` goes through every body in a row, each taking
about 12% less than the one before. Dead bodies are never in the way.

These always stop a bullet:

- **Terrain and water.** Never pierced. At a shallow angle a bullet can
  skip off them.

## What it hits

- **Every body** along the path takes the shot, nearest first, at the
  damage the round still has when it gets there (one hitmarker for the
  shot). Falloff counts the whole distance flown, through walls too, and
  armour and headshots work as usual. A hit through a wall gives a
  hitmarker like any other.
- **A Destructible** (docs/PROPS.md) takes the bullet's damage at every
  surface on its path. It does not matter whether the bullet went through,
  glanced off or stopped. A pane of glass breaks and the bullet carries on.

Everyone sees a tracer down each stretch of the path. There is a hole where
the bullet went in, another where it came out, and a mark where it glanced.

## Weapon stats

Both are optional, in the weapon's module.

```lua
penetration = 3,     -- power: studs of wood (density 1) it can go through; a body costs 2.5
collateral = 3,      -- bodies one round goes through at most (instead of sv_collateral_max); 0: none
ricochet = {         -- or false: never
	chance = 0.25,   -- at a grazing hit, before the material's bounce
	maxAngle = 20,   -- degrees off the surface where the chance reaches 0
	damage = 0.6,    -- of what it carried, after a glance
	bounces = 1,     -- most glances per shot
	spread = 3,      -- degrees of scatter off the mirror direction
},
```

**Defaults.** Without `penetration`, a weapon's power comes from its slot
and damage: 2.5 for a primary or 1.4 for anything else, times
`damage / 30` (held between 0.75 and 1.6). A weapon with a `range` under 20
(a blade) gets none. Without `ricochet`, every gun gets the values above.

| Weapon (examples) | Damage | Power |
|---|---|---|
| AK-47 | 36 | 3.0 |
| Negev | 35 | 2.9 |
| M4A1 | 22 | 1.9 |
| Glock | 30 | 1.4 |
| USP | 25 | 1.2 |

## Materials

**Density** is the cost per stud of thickness. Anything not listed here
costs 2.5.

| Material | Density |
|---|---|
| ForceField | 0.1 |
| Glass | 0.25 |
| Fabric | 0.5 |
| Foil | 0.8 |
| Wood, WoodPlanks | 1 |
| Plastic, SmoothPlastic, Neon | 1.2 |
| Ice | 2 |
| Concrete, Brick | 4 |
| Cobblestone, Pebble, Marble, Granite, Slate | 5 |
| Metal, DiamondPlate, CorrodedMetal | 6 |

Some examples with a rifle (power 3):

- A 1-stud plastic wall: through, with about 2/3 of the damage left.
- 1 stud of wood planks: through, with about 70% left.
- 1 stud of concrete: stops it.
- Half a stud of concrete: through, at half damage.

A pistol (power 1.4) gets through a 1-stud plastic wall with about 40% left.

**Bounce** multiplies the ricochet chance. Anything not listed here is 1.

| Material | Bounce |
|---|---|
| Metal, DiamondPlate | 1.5 |
| CorrodedMetal | 1.3 |
| Ice | 1.2 |
| Water, Plastic, SmoothPlastic | 0.8 |
| Wood, WoodPlanks | 0.4 |
| Glass | 0.2 |
| Fabric, Grass, LeafyGrass, Sand, Ground, Mud, Snow | 0 |

Both tables are `BulletPath.DENSITY` and `BulletPath.BOUNCE`. A pack can
change entries in them at load.

## Settings

| Cvar | Default | |
|---|---|---|
| `sv_penetration` | 1 | 0: every bullet stops at the first thing it hits |
| `sv_penetration_scale` | 1 | every weapon's power, times this (cheat) |
| `sv_penetration_body` | 2.5 | power a body costs a round going through it |
| `sv_collateral_max` | 5 | bodies one round goes through at most; 0: every round stops in the first |
| `sv_ricochet` | 1 | 0: nothing glances off anything |
| `sv_ricochet_scale` | 1 | every weapon's ricochet chance, times this (cheat) |

## From code

```lua
local BulletPath = require(game.ReplicatedStorage.BulletPath)
local segments = BulletPath.Trace(origin, dir, range, stats, raycastParams, seed)
-- { from, to, mult, dist, kind = "end"|"stop"|"body"|"pierce"|"ricochet",
--   hit = RaycastResult, exit = Vector3 (pierce) }
BulletPath.Power(stats)     -- the weapon's power, scaled
BulletPath.Ricochet(stats)  -- its ricochet settings, or nil
```

A shot from something that is not a player, such as an NPC's rifle
(`Registry.WeaponServer.ShootFrom`), follows the same path.
Nobody predicts it, so its ricochets roll from a fresh seed.
