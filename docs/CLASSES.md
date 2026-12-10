# Classes, projectiles, drones and turrets

Glacier's classes work the way Terraria's do: **what you hold and wear
decides your class**. Nobody picks one. A weapon fights as a class, and gear
you wear makes that class stronger.

| Class | What it fights with | What its gear adds |
|---|---|---|
| `melee` | swords, clubs, knives (melee slot, or `range` under 20) | `damage`, `speed` |
| `ranged` | guns (anything with a `fireRate`) | `damage`, `speed` |
| `rogue` | thrown weapons | `stealth`, `stealthRegen`, `stealthStrike` |
| `healer` | heal-or-harm bolts | `heal` |
| `engineer` | drones and turrets | `drones`, `turrets`, `buildSpeed` |

Every class also takes `damage` and `speed`, and a bonus under `all` counts
for every class.

## A weapon's class

A weapon says `class = "rogue"` (or any of the five). If it doesn't, the
class is worked out from its shape:

1. a `projectile` with `heal` is **healer**;
2. `slot = "melee"`, or a `range` under 20, is **melee**;
3. anything with a `fireRate` is **ranged**.

`Glacier.ClassOf(stats)` gives the answer.

## Bonuses

Bonuses come from **sources**. A source is one piece of gear, one perk or
one buff, and each gives `{ [class] = { [key] = n } }`. Sources add up.

```lua
Glacier.SetClassBonus(plr, "hood", { rogue = { damage = 0.1, stealth = 100 } })
Glacier.SetClassBonus(plr, "hood", nil)   -- taken off
Glacier.ClassBonus(plr, "rogue", "damage") --> 0.1 (with `all`)
```

- **`damage`:** a share. 0.1 is +10% damage with that class's weapons.
- **`speed`:** a share. 0.1 is +10% fire rate, or swing rate for melee.
- **Where they live:** as `Class_<class>_<key>` attributes on the Player, so
  both sides read the same numbers.
- **Console:** `class_status` lists yours and where each comes from.
  `class_bonus <class> <key> <value>` (a cheat) sets one by hand.

## Projectiles

A weapon with `projectile = { ... }` throws or fires something that flies
instead of a hitscan round.

```lua
projectile = {
	speed = 110,     -- studs/s it leaves at (120)
	gravity = 0.35,  -- share of sv_gravity (0.5; 0 flies straight)
	radius = 0.2,    -- how fat it is, for hitting (0.25)
	life = 2.5,      -- seconds before it is gone (3)
	pierce = 0,      -- bodies it goes through before it stops (0)
	heal = 14,       -- a heal-or-harm bolt (below)
	model = "self",  -- look: a copy of the weapon's own model, spinning
	color = Color3.fromRGB(110, 235, 130),  -- look: a glowing ball
},
```

- **The server flies it:** it decides what it hits, whether that's a player
  where they are now, an NPC, a dummy or a wall. Breakable props take its
  damage.
- **Your own appears at once:** your screen draws it leaving your muzzle the
  moment you fire. Everyone else's appears when the server says so.
- **Turrets too:** `WeaponServer.ShootFrom` launches a projectile for a
  projectile weapon, so a turret can fire one.

## Healer: heal-or-harm bolts

A projectile with `heal` **mends an ally** it touches, by `heal` × (1 + the
healer's `heal` bonus), and **hurts anyone else** at the weapon's damage.
A heal shows a green hitmarker.

**Allies:**
- with `mp_coop` on, every player is an ally (Entropy Station turns it on);
- with it off, allies are players on the same real team (not "FFA");
- NPCs are nobody's ally.

## Rogue: stealth

Rogue gear with `stealth` gives a **meter** that holds that much.

- **Filling:** it fills while you hold back, 25 a second standing still and
  10 moving, faster with `stealthRegen`. It waits 0.6 s after an attack.
- **Emptying:** any attack empties it.
- **Stealth strike:** a rogue attack with the meter full is a stealth
  strike. It does 1.5× damage plus `stealthStrike`, and a thrown weapon goes
  through everyone in its way.
- **On screen:** the meter is a violet bar under the crosshair, bright when
  full.

## Engineer: drones and turrets

Five tagged things make it work. Tag them in Studio (Dev Tools' Tag tab) or
build them in a pack.

| Tag | What it is | Attributes |
|---|---|---|
| `DroneRoute` | a point on the drones' road | `Links` ("Name, Name"), `LinkRange`, `NoAutoLink` |
| `DroneDepot` | the base's store of materials | `Materials`, `DepotAccepts` |
| `DroneStation` | where drones live | `Owner` (UserId), `Drones` (map stations) |
| `TurretSite` | where a turret goes | `Owner`, `Cost`, `BuildTime`, `Weapon`, `TurretModel`, `TurretBuilt` |

### The road

- **Joining up:** route points within `sv_drone_linkrange` (40) that can see
  each other join up. `Links` joins named points at any distance, and
  `NoAutoLink` leaves a point joined only by its `Links`.
- **Flying it:** a drone flies straight when nothing is in the way.
  Otherwise it goes to the nearest point it can see, along the road by A*,
  and off at the point nearest where it's going.

### The depot

- **Depositing:** players press E on a depot to put materials in. Every
  item whose module says `material = n` is worth n.
- **Choosing what it takes:** `DepotAccepts = "ScrapMetal=1, Wire=2"`
  lists what one depot takes instead.
- **Topping up:** `depot_give 20` (a cheat) adds 20 to every depot.

### The job

A drone with nothing to do repeats this:

1. finds the nearest empty site its station serves, which a depot can pay
   for;
2. flies to that depot and takes the cost (`sv_turret_cost`, 5, or the
   site's `Cost`);
3. flies to the site and builds the turret (`sv_turret_buildtime`, 6 s,
   faster with `buildSpeed`);
4. flies home.

### Stations and sites

- **Map stations:** a station with no `Owner` belongs to the map. It has
  `Drones` drones (1) and serves the map's sites, the ones with no `Owner`.
- **An engineer's station:** it has as many drones as their gear's
  `drones`, and serves the map's sites and their own.
- **Placing:** each engineer may place `sv_drone_stations` (1) stations.
- **Turret cap:** each engineer may have `sv_turret_cap` (2) turrets, plus
  their gear's `turrets`. Sites count towards it.
- **Who counts as an engineer:** anyone whose gear gives `drones` or
  `turrets`.

### Turrets

- **Shooting:** turrets shoot hostile NPCs in range and in sight, never
  players, with the owner's engineer `damage` bonus.
- **Weapon:** `Weapon` names a weapon module to fire, so a projectile weapon
  works too. Without one they fire a light built-in gun.
- **After a save:** `TurretBuilt = true` on a site says a turret stands
  there. Saves keep it, and a map can start with one built.

### Your own models

The plain drone, station and turret are **one box each**, for you to
design. Models at the ReplicatedStorage root (a pack's Assets can carry
them) replace them:
- **`DroneModel`:** the drone.
- **`DroneStationModel`:** the station.
- **`TurretModel`:** the turret. Give it a Model named `Head` to turn, with
  an Attachment named `Muzzle` in it; without a Head the whole box turns. A
  site's own `TurretModel` attribute names a different one.

Entropy Station's new items (the gear, the Throwing Knife, the Mending
Wand, the Drone Station, Turret Blueprint and Material Depot) are one box
each too, beside their modules.

### From a script

```lua
local ok, why = Glacier.EngineerCan(plr, "station")   -- or "site"
Glacier.PlaceDroneStation(plr, cframe)       --> station, or nil and why
Glacier.MarkTurretSite(plr, position)        --> site, or nil and why
Glacier.RemoveTurretSite(site)
Glacier.TurretSiteNear(plr, position, 6)
Glacier.EngineerAdopt(model, "site", plr.UserId)  -- a model your pack built
Glacier.DepotStock(depot)   Glacier.DepotAdd(depot, 10)
```

`drone_status` in the console lists the road, depots, stations and turrets.

## In Entropy Station

- **Gear:** wear it from the bag (right-click, **Wear**). Take it off on the
  Skills tab, which lists what you have on and your class bonuses. There's
  one piece per slot (head, body, legs, accessory), and it's kept in your
  save.
  - Rogue Hood: rogue +10% damage, a 100 stealth meter, +50% stealth strike.
  - Medic Armband: healer bolts mend 30% more.
  - Engineer Toolbelt: 1 drone, +1 turret, builds 25% faster.
  - Brawler Vest: melee +15% damage, +10% swing speed.
  - Marksman Goggles: ranged +10% damage, +5% fire rate.
- **Weapons:** the **Throwing Knife** (rogue, thrown) and the **Mending
  Wand** (healer bolts).
- **Builds:** **Drone Station**, **Turret Blueprint** (a turret site) and
  **Material Depot** are placed like any build and saved with the world. A
  depot's materials and the turrets standing on blueprints are saved too.
- **Materials:** Scrap Metal 1, Wire 1, Pipe 2, Circuit 2, Metal Plate 3.
- **Co-op:** `mp_coop` is on, so every player is an ally.

## The dev map

**EngineerDemo** is south-west of the spawns, around x −160, z −175. It has:
- a depot with 30 materials;
- a map station with 2 drones;
- a wall the drones go round by route points;
- three turret sites, the middle one already built.

Run `npc_create zed 3` near it to see the turrets fire.
